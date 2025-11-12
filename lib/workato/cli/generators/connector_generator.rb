# typed: false
# frozen_string_literal: true

module Workato
  module CLI
    module Generators
      class ConnectorGenerator < Thor::Group
        include Thor::Actions

        argument :path, type: :string
        class_option :scaffold,
                     type: :boolean,
                     default: false,
                     aliases: '-s',
                     desc: 'Create comprehensive directory structure with fixtures and organized specs'

        def self.source_root
          File.expand_path('../../../../templates', __dir__)
        end

        def create_root
          self.destination_root = path

          empty_directory '.'
          FileUtils.cd(path)
        end

        def create_gemfile
          template('Gemfile.erb', 'Gemfile')
        end

        def create_connector_file
          template('connector.rb.erb', 'connector.rb')
        end

        def create_spec_files
          template('.rspec.erb', '.rspec')

          say(<<~HELP)
            Please select default HTTP mocking behavior suitable for your project?

            1 - secure. Cause an error to be raised for any unknown requests, all request recordings are encrypted.
                        To record a new cassette you need set VCR_RECORD_MODE environment variable

                        Example: VCR_RECORD_MODE=once bundle exec rspec spec/actions/test_action_spec.rb

            2 - simple. Record new interaction if it is a new request, requests are stored as plain text and expose secret tokens.

          HELP

          @vcr_record_mode = ask('Your choice:')

          MasterKeyGenerator.new.call if @vcr_record_mode == '1'

          template('spec/spec_helper.rb.erb', 'spec/spec_helper.rb')
          template('spec/connector_spec.rb.erb', 'spec/connector_spec.rb')

          # Scaffold structure creation (interactive prompt or --scaffold flag)
          @scaffold_enabled = options[:scaffold] || ask_scaffold_preference
          create_scaffold_structure if @scaffold_enabled
        end

        def bundle_install
          bundle_command('install')
        end

        def show_next_steps
          say <<~HELP
            The new Workato Custom Connector project created at #{path}.

            Now, edit the created file. Add actions, triggers or methods and generate tests for them

            cd #{path} && workato generate test
          HELP
        end

        private

        attr_reader :vcr_record_mode

        def name
          File.basename(path)
        end

        # Based on workato-connector-sdk v1.3.17
        # Added scaffold support with interactive prompt and --scaffold flag
        def ask_scaffold_preference
          say ''
          say 'Would you like to scaffold your connector with recommended directory structure?'
          say 'This creates organized folders for fixtures and specs (fixtures/actions, spec/triggers, etc.)'
          say ''

          choice = ask('Create scaffold structure? (y/n):')
          %w[y yes].include?(choice.to_s.downcase)
        end

        def create_scaffold_structure
          say 'Creating scaffold structure...', :green

          # Create fixture subdirectories
          %w[actions triggers methods].each do |dir|
            empty_directory "fixtures/#{dir}"
          end

          # Create organized spec subdirectories
          %w[actions triggers methods].each do |dir|
            empty_directory "spec/#{dir}"
          end

          # Create README files for guidance
          create_file 'fixtures/README.md', fixtures_readme_content
          create_file 'spec/README.md', spec_readme_content

          say_status :create, 'fixtures/ directory structure (actions, triggers, methods)', :green
          say_status :create, 'organized spec/ directories', :green
        end

        def fixtures_readme_content
          <<~MARKDOWN
            # Fixtures Directory

            Test data organized by connector component type.

            ## Structure

            - `actions/` - Input/output JSON fixtures for action testing
            - `triggers/` - Sample webhook payloads and polling responses
            - `methods/` - Test data for reusable helper methods

            ## Usage

            Load fixtures in your specs:

            ```ruby
            let(:sample_input) { JSON.parse(File.read('fixtures/actions/create_record_input.json')) }
            let(:expected_output) { JSON.parse(File.read('fixtures/actions/create_record_output.json')) }

            it 'transforms input correctly' do
              result = action.execute(settings, sample_input)
              expect(result).to match(expected_output)
            end
            ```

            ## Naming Conventions

            - Use descriptive names: `create_user_input.json`, `create_user_output.json`
            - Include action/trigger name in filename for clarity
            - Use snake_case for filenames
            - Pair input/output fixtures with matching names
          MARKDOWN
        end

        def spec_readme_content
          <<~MARKDOWN
            # Spec Directory

            Organize specs by component type for better maintainability.

            ## Structure

            - `spec/actions/` - Tests for connector actions
            - `spec/triggers/` - Tests for triggers
            - `spec/methods/` - Tests for helper methods

            ## Example Test Structure

            ```ruby
            # spec/actions/create_user_spec.rb
            RSpec.describe 'actions/create_user', :vcr do
              let(:connector) { Workato::Connector::Sdk::Connector.from_file('connector.rb') }
              let(:settings) { Workato::Connector::Sdk::Settings.from_default_file }
              let(:action) { connector.actions.create_user }

              describe 'execute' do
                let(:input) { JSON.parse(File.read('fixtures/actions/create_user_input.json')) }

                subject(:output) { action.execute(settings, input) }

                context 'with valid input' do
                  it 'creates user successfully' do
                    expect(output).to include('id', 'email', 'created_at')
                  end

                  it 'returns expected structure' do
                    expected = JSON.parse(File.read('fixtures/actions/create_user_output.json'))
                    expect(output).to match(expected)
                  end
                end

                context 'with invalid email' do
                  let(:input) { { 'email' => 'invalid' } }

                  it 'raises error' do
                    expect { output }.to raise_error(/Invalid email/)
                  end
                end
              end
            end
            ```

            ## VCR Cassettes

            VCR automatically records HTTP interactions in `tape_library/`.
            Cassettes are encrypted if using secure mode.

            To re-record cassettes:
            ```bash
            VCR_RECORD_MODE=once bundle exec rspec spec/actions/create_user_spec.rb
            ```
          MARKDOWN
        end

        def bundle_command(command)
          say_status :run, "bundle #{command}"

          bundle_command = Gem.bin_path('bundler', 'bundle')

          require 'bundler'
          Bundler.with_original_env do
            exec_bundle_command(bundle_command, command)
          end
        end

        def exec_bundle_command(bundle_command, command)
          full_command = %("#{Gem.ruby}" "#{bundle_command}" #{command})
          if options[:quiet]
            system(full_command, out: File::NULL)
          else
            system(full_command)
          end
        end
      end
    end
  end
end
