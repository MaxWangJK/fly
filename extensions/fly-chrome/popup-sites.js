import {mountSiteConnections} from './site-permissions.js';
import {localizeCopilot} from './copilot-i18n.js';
localizeCopilot();
mountSiteConnections(document.getElementById('site-connections'));
