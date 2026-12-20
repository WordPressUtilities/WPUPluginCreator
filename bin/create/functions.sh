#!/bin/bash

function wpuplugincreator_set_values(){
    file_content=$(cat "${1}");
    file_content=${file_content//myplugin_classname/${plugin_classname}};
    file_content=${file_content//myplugin_name/${plugin_name}};
    file_content=${file_content//myplugin_id/${plugin_id}};
    file_content=${file_content//myplugin_lang/${translation_lang}};
    file_content=${file_content//author_id/${author_id}};
    file_content=${file_content//author_name/${author_name}};
    echo "${file_content}" > "${1}";
}

function wpuplugincreator_remove_markers(){
    _indent1=$'\n'"    ";
    _indent2=$'\n'"        ";
    file_content=$(cat "${_PLUGIN_FILE}");
    file_content=${file_content//${_indent1}"##VARS##"/""};
    file_content=${file_content//${_indent2}"##CONSTRUCT##"/""};
    file_content=${file_content//${_indent2}"##PLUGINS_LOADED##"/""};
    file_content=${file_content//${_indent2}"##PLUGINS_END_LOADED##"/""};
    file_content=${file_content//${_indent1}"##METHODS##"/""};
    echo "${file_content}" > "${_PLUGIN_FILE}";
}

function wpuplugincreator_replace_namespace(){
    # Try 2nd line
    _CURRENT_NAMESPACE=$(sed '2q;d' < "${1}");
    # Try 3rd line
    if [[ "${_CURRENT_NAMESPACE}" == '' ]];then
        _CURRENT_NAMESPACE=$(sed '3q;d' < "${1}");
    fi;
    _CURRENT_NAMESPACE=${_CURRENT_NAMESPACE//namespace/};
    _CURRENT_NAMESPACE=${_CURRENT_NAMESPACE//;/};
    _CURRENT_NAMESPACE=${_CURRENT_NAMESPACE// /};
    bashutilities_sed "s/${_CURRENT_NAMESPACE}/${2}/g" "${1}";
}

function wpuplugincreator_create_inc(){
    _INC_DIR="${_PLUGIN_DIR}inc/";
    if [[ ! -d "${_INC_DIR}" ]];then
        mkdir "${_INC_DIR}";
        cat <<EOT >> "${_INC_DIR}.htaccess";
deny from all
<FilesMatch "(^$)|(\.(css|js)$)">
    Allow From All
</FilesMatch>
EOT
    wpuplugincreator_protect_dir "${_INC_DIR}";
    fi;
}

function wpuplugincreator_create_github_actions(){
    local _hasgithub;
    local _default_branch_name;
    local _remote_github;
    local _remote_github_base;
    local _new_action;
    local _plugin_id=$(wpuplugincreator_get_plugin_id);
    if git remote get-url origin | grep -q github.com; then
        _hasgithub="1"
    else
        return 0;
    fi

    _default_branch_name=$(git rev-parse --abbrev-ref HEAD);
    if [[ "${_default_branch_name}" == 'HEAD' ]];then
        bashutilities_message "- Current branch name is HEAD, using main as default branch name." 'warning';
        _default_branch_name='main';
    fi;

    # Remote
    _remote_github_base=$(wpuplugincreator_get_github_repo_url)
    _remote_github="${_remote_github_base}/settings/actions";

    # Folder
    if [[ ! -d ".github/" ]];then
        mkdir "${_PLUGIN_DIR}.github";
        echo "deny from all" > "${_PLUGIN_DIR}.github/.htaccess";
    fi;
    if [[ ! -d ".github/workflows/" ]];then
        mkdir "${_PLUGIN_DIR}.github/workflows/";
    fi;

    # PHP
    local _php_file="${_PLUGIN_DIR}.github/workflows/php.yml";
    if [[ ! -f "${_php_file}" ]];then
        _new_action='1';
        cp "${_TOOLSDIR}github-actions-php.yml" "${_php_file}";
        bashutilities_sed "s/default_branch_name/${_default_branch_name}/g" "${_php_file}";
        echo '- Added PHP github actions.';
        echo "- Add [![PHP workflow](${_remote_github_base}/actions/workflows/php.yml/badge.svg 'PHP workflow')](${_remote_github_base}/actions) to your README.md"
    fi;

    # JS
    if [[ -d "${_PLUGIN_DIR}assets" && $(find "${_PLUGIN_DIR}assets/" -name "*.js" | wc -l) -gt 0 ]]; then
        local _js_file="${_PLUGIN_DIR}.github/workflows/js.yml";
        if [[ ! -f "${_js_file}" ]];then
            _new_action='1';
            local _eslint_file="${_PLUGIN_DIR}.eslintrc.json";
            local _eslint_old='';
            if [[ -f "${_eslint_file}" ]];then
                _eslint_old=$(cat "${_eslint_file}");
            fi;
            cp "${_TOOLSDIR}eslint.json" "${_eslint_file}";
            bashutilities_sed "s/wpuplugincreatorpluginid/${_plugin_id}/g" "${_eslint_file}";
            # Keep existing config values (globals, rules...) over the template
            if [[ -n "${_eslint_old}" ]];then
                php -r '$n=json_decode(file_get_contents($argv[1]),true);$o=json_decode($argv[2],true);if(is_array($n)&&is_array($o)){file_put_contents($argv[1],json_encode(array_replace_recursive($n,$o),JSON_PRETTY_PRINT|JSON_UNESCAPED_SLASHES)."\n");}' "${_eslint_file}" "${_eslint_old}";
            fi;
            cp "${_TOOLSDIR}github-actions-js.yml" "${_js_file}";
            bashutilities_sed "s/default_branch_name/${_default_branch_name}/g" "${_js_file}";
            echo '- Added JS github actions.';
            echo "- Add [![JS workflow](${_remote_github_base}/actions/workflows/js.yml/badge.svg 'JS workflow')](${_remote_github_base}/actions) to your README.md"
        fi;
    fi;

    # Confirm
    if [[ "${_new_action}" == '1' ]];then
        echo 'Do not forget to go to the actions settings to disable PR approval for actions:';
        echo "${_remote_github}";
    fi;
}

function wpuplugincreator_update_github_actions(){
    local _php_file="${_PLUGIN_DIR}.github/workflows/php.yml";
    local _js_file="${_PLUGIN_DIR}.github/workflows/js.yml";
    if [[ -f "${_php_file}" ]];then
        wpuplugincreator_update_github_actions_file "${_php_file}";
    fi;
    if [[ -f "${_js_file}" ]];then
        wpuplugincreator_update_github_actions_file "${_js_file}";
    fi;
}

function wpuplugincreator_update_github_actions_file(){
    local _file="${1}";
    local _branch_name=$(git rev-parse --abbrev-ref HEAD);
    if [[ "${_branch_name}" == 'HEAD' ]];then
        bashutilities_message "- Current branch name is HEAD, using main as default branch name." 'warning';
        _branch_name='main';
    fi;

    local _branch_name_before1='\[ master \]';
    local _branch_name_before2='\[ main \]';
    local _branch_name_after="\[ ${_branch_name} \]";
    if [[ -f "${_file}" ]];then
        # Fix branch name
        bashutilities_sed "s/${_branch_name_before1}/${_branch_name_after}/g" "${_file}";
        bashutilities_sed "s/${_branch_name_before2}/${_branch_name_after}/g" "${_file}";
        # Update checkout version
        bashutilities_sed "s#actions/checkout@v2#actions/checkout@v3#g" "${_file}";
    fi;
}

# Uninstall
function wpuplugincreator_update_uninstall(){
    local _uninstall_file="${1}/uninstall.php";
    if [[ -f "${_uninstall_file}" ]];then
        echo $(bashutilities_message  "- There is already an uninstall file." 'success' 'nowarn');
        return 0;
    fi;

    if [[ "$(pwd)" == *"mu-plugins"* ]]; then
        echo $(bashutilities_message  "- Uninstall file creation skipped for mu-plugins." 'warning' 'nowarn');
        return 0;
    fi;

    bashutilities_bury_copy "${_TOOLSDIR}uninstall.php" "${_uninstall_file}";
    bashutilities_sed "s/wpuplugincreatorpluginid/${2}/g" "${_uninstall_file}";
    echo $(bashutilities_message  "- Uninstall file has been installed." 'success' 'nowarn');
}

function wpuplugincreator_protect_dir(){
    local _dir="${1}";
    local _protection_file="${_dir}/.htaccess";
    local _protection_index="${_dir}/index.php";
    if [[ -d "${_dir}" ]];then
        if [[ ! -f "${_protection_file}" ]];then
            echo "- Protecting dir ${_dir}";
            echo 'deny from all' > "${_protection_file}";
        fi;
        if [[ ! -f "${_protection_index}" ]];then
            echo "- Protecting index dir ${_dir}";
            echo '<?php /* Silence */' > "${_protection_index}";
        fi;
    fi;
}

function wpuplugincreator_install_wpcli(){
    cd "${_SOURCEDIR}";
    if [ -f "${_WPCLISRC}" ]; then
        rm -rf "${_WPCLISRC}";
    fi;
    echo '# WP-CLI : Installation in progress';
    curl https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar --output "${_WPCLISRC}";
    chmod +x "${_WPCLISRC}";
    cd "${_CURRENT_DIR}";
}

function wpuplugincreator_regenerate_languages() {
    local _dir="${1}"
    if ls "${_dir}"/*.l10n.php &>/dev/null; then
        rm "${_dir}"/*.l10n.php
    fi
    wpuplugincreator_wpcli_command i18n make-php "${_dir}"
    echo $(bashutilities_message "- Languages have been regenerated." 'success' 'nowarn')
}

function wpuplugincreator_get_github_repo_url(){
    local _remote_github;
    if git remote get-url origin | grep -q github.com; then
        _remote_github=$(git config --get remote.origin.url);
        _remote_github=${_remote_github/\.git/};
        _remote_github=${_remote_github/git\@github/https\:\/\/github};
        echo "${_remote_github}";
    fi
}

function wpuplugincreator_get_plugin_id(){
    local _plugin_id;
    local _tmp_plugin_id=$(basename "${_CURRENT_DIR}");
    if [ -f "${_CURRENT_DIR}/${_tmp_plugin_id}.php" ]; then
        echo "${_tmp_plugin_id}";
        return 0;
    fi;

    local _php_file
    local _text_domain
    for _php_file in "${_CURRENT_DIR}"/*.php; do
        if [[ ! -f "${_php_file}" ]]; then
            continue
        fi
        _text_domain=$(grep -i -m1 'Text Domain:' "${_php_file}" 2>/dev/null | cut -d: -f2- | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
        if [[ -n "${_text_domain}" ]]; then
            echo "${_text_domain}"
            return 0
        fi
    done

    read -p "- Plugin main file not found. Please provide the plugin id (folder name) : " _plugin_id;
    echo "${_plugin_id}";
}

function wpuplugincreator_create_gitignore(){
    local _dir="${_PLUGIN_DIR:-./}";
    local _file="${_dir}.gitignore";
    local _entries=("node_modules" "vendor" ".DS_Store" "*.mo.php");
    if [[ ! -e "${_dir}.git" ]];then
        return 0;
    fi;

    if [[ ! -f "${_file}" ]];then
        touch "${_file}";
    fi;

    # Avoid appending to an unterminated last line
    if [[ -s "${_file}" && -n "$(tail -c1 "${_file}")" ]];then
        echo >> "${_file}";
    fi;

    for _entry in "${_entries[@]}"; do
        if ! grep -qxF "${_entry}" "${_file}"; then
            echo "${_entry}" >> "${_file}";
        fi;
    done;
}

###################################
## Tested up to
###################################

function wpuplugincreator_update_tested_up_to(){
    local _plugin_file="${1}";
    local _current=$(bashutilities_search_extract_file "Tested up to:" "" "${_plugin_file}");
    local _required=$(bashutilities_search_extract_file "Requires at least:" "" "${_plugin_file}");
    local _local=$(wpuplugincreator_wpcli_command core version 2>/dev/null | cut -d. -f1,2);
    local _target=$(printf '%s\n' "${_current}" "${_required}" "${_local}" | grep . | sort -V | tail -1);
    if [[ "${_target}" == "" || "${_target}" == "${_current}" ]]; then
        return;
    fi;
    if [[ "${_current}" == "" ]]; then
        bashutilities_add_before_marker "License:" "Tested up to: ${_target}" "${_plugin_file}";
    else
        bashutilities_sed "s#Tested up to: ${_current}#Tested up to: ${_target}#g" "${_plugin_file}";
    fi;
    echo "- Set 'Tested up to' to ${_target}.";
}
