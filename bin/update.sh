#!/bin/bash

###################################
## Check if it's a plugin folder
###################################

if [[ $(pwd) == *"wp-content/themes"* && "${2}" != "only-dependencies"  ]];then
    bashutilities_message  "This is a theme folder, not a plugin folder." 'error';
    return;
fi;


###################################
## Update on main file
###################################

# Helper for version

function wpuplugincreator_update_main_file_version_replace(){
    # Put Requires version if missing
    local _search_str="${1}";
    local _latest_version="${2}";
    local _plugin_file="${3}";

    if ! grep -q "${_search_str}" "${_plugin_file}" && grep -q "License:" "${_plugin_file}"; then
        # Insert it before License
        bashutilities_add_before_marker "License:" "${_search_str}: ${_latest_version}" "${_plugin_file}";
        echo "- Add missing '${_search_str}'."
    fi
    # Check latest version
    _req_version=$(bashutilities_search_extract_file "${_search_str}:" "" "${_plugin_file}");
    if [[ "${_req_version}" != "" &&  "${_req_version}" != "${_latest_version}" ]];then
        bashutilities_sed "s#${_search_str}: ${_req_version}#${_search_str}: ${_latest_version}#g" "${_plugin_file}";
    fi;
}

# Main function

function wpuplugincreator_update_main_file(){
    local _plugin_id=$(wpuplugincreator_get_plugin_id);
    local _PLUGIN_DIR="./";
    local _plugin_file="${_plugin_id}.php";

    # Check if main file exists
    if [[ ! -f "${_plugin_file}" ]];then
        return 0;
    fi;

    # Update loading method of textdomain
    if [ -d "${_PLUGIN_DIR}lang" ] && ! grep -q load_muplugin_textdomain "${_plugin_file}" && grep -q load_plugin_textdomain "${_plugin_file}"; then
        bashutilities_sed "s/load_plugin_textdomain('.*/##marker_textdomain##/g" "${_plugin_file}";

        local _plugin_desc=$(bashutilities_search_extract_file "Description: " "" "${_plugin_file}");
        if [[ "${_plugin_desc}" == "" ]];then
            _plugin_desc="PLUGIN DESCRIPTION";
        fi;

        local _content=$(cat << _content_
\$lang_dir = dirname(plugin_basename(__FILE__)) . '/lang/';
if (strpos(__DIR__, 'mu-plugins') !== false) {
    load_muplugin_textdomain('${_plugin_id}', \$lang_dir);
} else {
    load_plugin_textdomain('${_plugin_id}', false, \$lang_dir);
}
\$this->plugin_description = __('${_plugin_desc}', '${_plugin_id}');
_content_
);
        bashutilities_add_after_marker '##marker_textdomain##' "${_content}" "${_plugin_file}";
        bashutilities_sed "s/##marker_textdomain##//g" "${_plugin_file}";
        echo '- Update lang loading method.'
    fi

    # Detect an invalid check
    if grep -q "!load_plugin_textdomain" "${_plugin_file}"; then
        bashutilities_message  "- The check with load_plugin_textdomain is not recommended." 'warning';
    fi

    # Detect if not hooks target after_setup_theme or init
    if ! grep -q "add_action('after_setup_theme'" "${_plugin_file}" && ! grep -q "add_action('init'" "${_plugin_file}"; then
        bashutilities_message  "- No hooks target after_setup_theme or init, translation may be loaded incorrectly." 'warning';
    fi

    # Fix button call
    bashutilities_sed "s/echo submit_button/submit_button/g" "${_plugin_file}";

    # Check http
    if grep -q "http:" "${_plugin_file}";then
        local need_http_replace=$(bashutilities_get_yn "- Do you want to replace http by https ?" 'y');
        if [[ "${need_http_replace}" == 'y' ]];then
            bashutilities_sed "s/http:/https:/g" "${_plugin_file}";
            echo '- Replaced http by https.'
        fi;
    fi;

    # Replace dirname
    if grep -q "dirname( __FI" "${_plugin_file}" || grep -q "dirname(__FI" "${_plugin_file}"; then
        bashutilities_sed "s/dirname( __FILE__ )/__DIR__/g" "${_plugin_file}";
        bashutilities_sed "s/dirname(__FILE__)/__DIR__/g" "${_plugin_file}";
        echo '- Replaced dirname( __FILE__ ) by __DIR__.'
    fi;

    # Put Update URI if missing
    if ! grep -q "Update URI" "${_plugin_file}" && grep -q "Plugin URI" "${_plugin_file}"; then
        # Find line containing the Plugin URI
        local _update_string=$(grep 'Plugin URI' "${_plugin_file}");
        # Replace name by Update URI
        local _new_update_string="${_update_string/Plugin URI/Update URI}"
        # Insert it after the original
        bashutilities_add_after_marker "${_update_string}" "${_new_update_string}" "${_plugin_file}";
        echo '- Add missing Update URI.'
    fi

    # Put Text Domain if missing
    wpuplugincreator_update_main_file_version_replace "Text Domain" "${_plugin_id}" "${_plugin_file}";

    # Put Domain Path if missing
    if [[ -f "lang/${_plugin_id}-fr_FR.po" ]]; then
        wpuplugincreator_update_main_file_version_replace "Domain Path" "/lang" "${_plugin_file}";
    fi

    # Add required WordPress version
    wpuplugincreator_update_main_file_version_replace "Requires at least" "6.9" "${_plugin_file}";

    # Update tested WordPress version
    wpuplugincreator_update_tested_up_to "${_plugin_file}";

    # Add PHP Version
    wpuplugincreator_update_main_file_version_replace "Requires PHP" "8.0" "${_plugin_file}";

    # Add Network Settings
    if ! grep -q "Network:" "${_plugin_file}"; then
        wpuplugincreator_update_main_file_version_replace "Network" "Optional" "${_plugin_file}";
    fi

    # Use require_once
    bashutilities_sed "s#include dirname#require_once dirname#g" "${_plugin_file}";
    bashutilities_sed "s#include __DIR__#require_once __DIR__#g" "${_plugin_file}";

    # Fix for templates
    bashutilities_sed "s#require_once __DIR__ . '/inc/tpl#include __DIR__ . '/inc/tpl#g" "${_plugin_file}";
    bashutilities_sed "s#require_once __DIR__ . '/tpl#include __DIR__ . '/tpl#g" "${_plugin_file}";

    # Fix invalid hooks
    bashutilities_sed "s#add_filter('plugins_loaded'#add_action('plugins_loaded'#g" "${_plugin_file}";

    # Add public prefix to methods without visibility
    bashutilities_sed "s#    function#    public function#g" "${_plugin_file}";
    # Fix for anonymous functions
    bashutilities_sed "s#public function (#function (#g" "${_plugin_file}";

    # Avoid double semicolon
    bashutilities_sed "s#;;#;#g" "${_plugin_file}";

    # Replace strip_tags by wp_strip_all_tags
    bashutilities_sed "s#strip_tags(#wp_strip_all_tags(#g" "${_plugin_file}";

    # Uninstall
    wpuplugincreator_update_uninstall "." "${_plugin_id}";

}

###################################
## Update github actions
###################################

function wpuplugincreator_update_check_github_actions(){
    # Github actions
    local _github_actions_dir=".github/workflows/";
    local _php_workflow="${_github_actions_dir}php.yml";
    local _js_workflow="${_github_actions_dir}js.yml";
    if [[ ! -d "${_github_actions_dir}" ]];then
        local _has_github_actions='n';
        if git remote -v | grep -q 'github.com'; then
            _has_github_actions=$(bashutilities_get_yn "- Do you need github actions ?" 'y');
        fi
        if [[ "${_has_github_actions}" == 'y' ]];then
            wpuplugincreator_create_github_actions;
        fi;
    else
        bashutilities_message  "- Github actions are already installed." 'success' 'nowarn';
        local _reinstall_github_actions=$(bashutilities_get_yn "- Do you want to reinstall github actions ?" 'n');
        if [[ "${_reinstall_github_actions}" == 'y' ]];then
            rm -Rf "${_github_actions_dir}";
            wpuplugincreator_create_github_actions;
        else
            wpuplugincreator_update_github_actions;
        fi;
    fi;
}

###################################
## License
###################################

function wpuplugincreator_update_license(){
    local _license_file="LICENSE";
    local _need_license_file="y";
    local _current_license_content='';
    local _mode='update';

    # Stop if repo is not from github
    if ! git remote -v | grep -q 'github.com'; then
        return 0;
    fi;

    # Check if license file exists
    if [[ ! -f "${_license_file}" ]];then
        _mode='create';
        echo '- No license file found.';
        _need_license_file=$(bashutilities_get_yn "- Do you want to add a license file ?" 'y');
    else
        _current_license_content=$(cat "${_license_file}");
    fi;

    if [[ "${_need_license_file}" == 'n' ]];then
        return 0;
    fi;

    # Refresh the Copyright time
    local _current_year=$(date +"%Y");
    local _license_content=$(cat "${_TOOLSDIR}/LICENSE");
    local _license_content_new=$(echo "${_license_content}" | sed "s/CURRENT_YEAR/${_current_year}/");
    echo "${_license_content_new}" > "${_license_file}";

    if [[ "${_mode}" == 'create' ]];then
        bashutilities_message  "- License file has been created." 'success';
    else
        if [[ "${_current_license_content}" == "${_license_content_new}" ]];then
            bashutilities_message  "- License file is already up-to-date." 'success' 'nowarn';
        else
            bashutilities_message  "- License file has been updated." 'success';
        fi;
    fi;
}


###################################
## Dependencies
###################################

function wpuplugincreator_update_dependency(){
    local _CLASS_FILE="${i}/${i}.php";
    if [[ -f "inc/${_CLASS_FILE}" ]];then
        _CLASS_FILE="inc/${_CLASS_FILE}";
    fi;
    if [[ ! -f "${_CLASS_FILE}" ]];then
        if [[ -f "inc/${i}.php" ]];then
            bashutilities_message "- “${i}” is installed but invalid !" 'error';
            return 0;
        fi;
        bashutilities_message "- “${i}” is not installed." 'warning' 'nowarn';
        return 0;
    fi;

    local _CLASS_NAME="${i}";
    local _CLASS_DIR=$(dirname "${_CLASS_FILE}");
    local _CLASS_SRC_DIR="${_TOOLSDIR}wpubaseplugin/inc/${_CLASS_NAME}/";
    local _CLASS_SRC_FILE="${_CLASS_SRC_DIR}${_CLASS_NAME}.php";

    local _v_src=$(bashutilities_search_extract_file "Version: " "" "${_CLASS_SRC_FILE}" );
    local _v_proj=$(bashutilities_search_extract_file "Version: " "" "${_CLASS_FILE}" );

    # Extract namespace
    local _namespace=$(bashutilities_search_extract_file "namespace " ";" "${_CLASS_FILE}" );

    # Replace file by latest
    rm -rf "${_CLASS_DIR}";
    cp -R "${_CLASS_SRC_DIR}" "${_CLASS_DIR}";

    # Fix namespace
    wpuplugincreator_replace_namespace "${_CLASS_FILE}" "${_namespace}"

    # Success message
    if [[ "${_v_src}" == "${_v_proj}" ]];then
        bashutilities_message  "- “${i}” is already up-to-date." 'success' 'nowarn';
    else
        bashutilities_message "- “${i}” has been updated !" 'success';
    fi;
}

for i in "${_DEPENDENCY_LIST[@]}"; do
    bashutilities_message  "# Updating “${i}” if installed." 'notice' 'nowarn';
    wpuplugincreator_update_dependency "${i}";
done;

function wpuplugincreator_update_chartjs(){
    local _chartjs_file="assets/${1}";
    if [[ ! -f "${_chartjs_file}" ]];then
        return 0;
    fi;
    bashutilities_message  "# Updating “${1}”." 'notice' 'nowarn';
    local _chartjs_tmp="${_chartjs_file}.tmp";
    if ! curl -fsSL "https://cdn.jsdelivr.net/npm/chart.js" --output "${_chartjs_tmp}" || [[ ! -s "${_chartjs_tmp}" ]];then
        rm -f "${_chartjs_tmp}";
        bashutilities_message "- “${1}” could not be downloaded." 'error';
        return 0;
    fi;
    if cmp -s "${_chartjs_tmp}" "${_chartjs_file}";then
        rm -f "${_chartjs_tmp}";
        bashutilities_message  "- “${1}” is already up-to-date." 'success' 'nowarn';
        return 0;
    fi;
    mv "${_chartjs_tmp}" "${_chartjs_file}";
    bashutilities_message "- “${1}” has been updated !" 'success';
}
wpuplugincreator_update_chartjs "chart.js";
wpuplugincreator_update_chartjs "chart.umd.min.js";


###################################
## Protection
###################################

function wpuplugincreator_update_protect(){
    local _dir;
    local js_files;
    local css_files;

    # Protect subdirectories
    for _dir in {"src","inc","lang","vendor","tests","bin"}; do
        wpuplugincreator_protect_dir "${_dir}";
    done;

    # Protect main dir
    js_files=$(find "." -type f -name "*.js")
    css_files=$(find "." -type f -name "*.css")
    if [[ -z $js_files && -z $css_files ]]; then
        wpuplugincreator_protect_dir ".";
    fi

    echo "- All directories have been protected."
}


###################################
## Check code
###################################

function wpuplugincreator_update_check_code(){
    local _plugin_id=$(wpuplugincreator_get_plugin_id);
    local _PLUGIN_DIR="./";
    local _plugin_file="${_plugin_id}.php";

    # Check if main file exists
    if [[ ! -f "${_plugin_file}" ]];then
        return 0;
    fi;

    php "${_TOOLSDIR}/update-code.php" "${_PLUGIN_DIR}/${_plugin_file}";
}


###################################
## Check unescaped translations in attributes
###################################

function wpuplugincreator_update_check_unescaped_translations(){
    local _unescaped_results;
    _unescaped_results=$(find . \
        -type d \( -name node_modules -o -name vendor -o -name .git \) -prune -o \
        -type f -name "*.php" -print0 | xargs -0 grep -Hn '"'"'"' \. _' 2>/dev/null);
    if [[ -n "${_unescaped_results}" ]]; then
        bashutilities_message "- Unescaped translation in attribute detected (use esc_attr__ or esc_html__):" 'error';
        while IFS= read -r line; do
            echo "-  ${line}";
        done <<< "${_unescaped_results}";
    fi;
}

###################################
## Check abspath protection
###################################

function wpuplugincreator_update_add_abspath_protection() {
    local start_of_file;
    # Find and process all PHP files in the directory and subdirectories
    find . \
        -type d \( -name node_modules -o -name vendor -o -name .git \) -prune -o \
        -type f -name "*.php" -print | while read -r file; do
        # Check if the file does not contain "defined('ABSPATH')" or "wp-load.php" and contains more than a line
        if ! grep -q "defined('ABSPATH')" "$file" && [ $(grep -c . "$file") -gt 1 ] && [[ "$file" != *"l10n.php" ]] && ! grep -q "wp-load.php" "$file" && ! grep -qE 'extends \\?WP_UnitTestCase' "$file" && ! grep -qi "phpunitpolyfills" "$file"; then
            start_of_file=$(head -n 1 "$file");
            if [ "${start_of_file:0:5}" != '<?php' ]; then
                bashutilities_insert_at_beginning "<?php defined('ABSPATH') || die; ?>" "$file";
            elif grep -q "namespace" "$file"; then
                bashutilities_add_after_first_marker "namespace" "defined('ABSPATH') || die;" "$file"
            elif ! grep -q "<\?php" "$file"; then
                bashutilities_insert_at_beginning "<?php defined('ABSPATH') || die; ?>\n" "$file";
            else
                bashutilities_add_after_first_marker "<\?php" "defined('ABSPATH') || die;" "$file"
            fi
        fi
    done
}


###################################
## Check translations
###################################

function wpuplugincreator_update_translations(){
    if [ ! -d "${_PLUGIN_DIR}lang" ]; then
        return 0;
    fi;

    # Find all .po files in the lang directory and check that they all contain the same number of entries
    local nb_entries=-1;
    local _msgid_count;
    local inconsistent_files=();
    local po_file;
    local missing_count;
    local files_with_missing_translations=();
    local keywords_list_val="__;_e;_x:1,2c;_n:1,2;esc_attr__;esc_html__;esc_attr_e;esc_html_e";
    local full_keywords_list="X-Poedit-KeywordsList: ${keywords_list_val}";
    for po_file in "${_PLUGIN_DIR}lang/"*.po; do
        if [ -f "$po_file" ]; then
            _msgid_count=$(grep -c '^msgid ' "$po_file");
            if [ $nb_entries -eq -1 ]; then
                nb_entries=$_msgid_count;
            elif [ $_msgid_count -ne $nb_entries ]; then
                inconsistent_files+=("$po_file");
            fi;

            # Check for empty msgstr entries
            missing_count=$(grep -c '^msgstr ""$' "$po_file");
            if [ $missing_count -gt 0 ]; then
                files_with_missing_translations+=("$po_file");
            fi;

            # Ensure X-Poedit-KeywordsList is consistent
            if ! grep -q "${keywords_list_val}" "$po_file"; then
                # Add or update the X-Poedit-KeywordsList
                if grep -q "^\"X-Poedit-KeywordsList:" "$po_file"; then
                    bashutilities_sed "s/^\"X-Poedit-KeywordsList:.*$/\"${full_keywords_list}\\\\n\"/g" "$po_file";
                else
                    bashutilities_add_before_marker "^\"Language:" "\"${full_keywords_list}\\\\n\"" "$po_file";
                fi;
                echo "- Updated X-Poedit-KeywordsList in ${po_file}."
            fi;
        fi;
    done;

    if [ ${#inconsistent_files[@]} -gt 0 ]; then
        bashutilities_message "- The following translation files have an inconsistent number of entries:" 'warning';
        for po_file in "${inconsistent_files[@]}"; do
            bashutilities_message "  - $po_file" 'warning';
        done;
    else
        bashutilities_message "- All translation files are consistent with ${nb_entries} entries." 'success' 'nowarn';
    fi;

    if [ ${#files_with_missing_translations[@]} -gt 0 ]; then
        bashutilities_message "- The following translation files have missing translations:" 'warning';
        for po_file in "${files_with_missing_translations[@]}"; do
            bashutilities_message "  - $po_file" 'warning';
        done;
        bashutilities_message "Please complete the translations in these files." 'warning';
    else
        bashutilities_message "- No missing translations found in the translation files." 'success' 'nowarn';
    fi;

}

###################################
## Check main branch
###################################

function wpuplugincreator_migrate_from_master_to_main(){
    local _migrate_branch='n';
    local _current_branch_name=$(git rev-parse --abbrev-ref HEAD);
    if [[ "${_current_branch_name}" == 'master' ]];then
        _migrate_branch=$(bashutilities_get_yn "- Do you want to migrate the main branch from master to main ?" 'y');
    fi;
    if [[ "${_migrate_branch}" == 'y' ]];then
        git add .;
        git branch -m master main;
        wpuplugincreator_update_github_actions;
        local _remote_github_base=$(wpuplugincreator_get_github_repo_url);
        bashutilities_message  "- The current branch is now 'main'." 'success';
        bashutilities_message "Do not forget to change the default branch in the repository settings: ${_remote_github_base}/settings" 'warning';
        bashutilities_message "Do not forget to push the branch once your commit is done : git push -u origin main;" 'warning';
    fi;
}


###################################
## Calls
###################################

if [[ "${2}" == "only-dependencies" ]];then
    bashutilities_message  "# Only dependencies have been updated." 'success';
    return;
fi;

wpuplugincreator_update_main_file;
wpuplugincreator_update_license;
wpuplugincreator_update_protect;
wpuplugincreator_update_check_code;
wpuplugincreator_update_add_abspath_protection;
wpuplugincreator_create_gitignore;
wpuplugincreator_update_check_unescaped_translations;
wpuplugincreator_update_translations;
wpuplugincreator_update_check_github_actions;
wpuplugincreator_migrate_from_master_to_main;
