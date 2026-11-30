import 'package:curitalk/core/network/network.dart';
import 'package:curitalk/features/conversation/domain/conversation_models.dart';
import 'package:curitalk/features/conversation/domain/conversation_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ApiConversationRepository
    implements
        ConversationRepository,
        CustomFocusConversationRepository,
        ConversationDeletionRepository,
        UnreadConversationRepository,
        SuggestedConversationRepository {
  const ApiConversationRepository(this.apiClient);

  final ApiClient apiClient;

  @override
  Future<int> unreadReplyCount() async => (await apiClient.get<int>(
    'conversations/unread/',
    decodeData: _decodeUnreadCount,
  )).data;

  @override
  Future<int> markRepliesRead(
    String conversationId,
    List<String> messageIds,
  ) async => (await apiClient.post<int>(
    'conversations/$conversationId/read/',
    data: {'message_ids': messageIds},
    decodeData: _decodeUnreadCount,
  )).data;

  static int _decodeUnreadCount(Object? value) {
    if (value is! Map ||
        value['unread_count'] is! int ||
        (value['unread_count'] as int) < 0) {
      throw const FormatException('Invalid unread reply count.');
    }
    return value['unread_count'] as int;
  }

  @override
  Future<SuggestedConversationResponse> startSuggestedFreeChat({
    String ttsAccent = 'us',
    required String topicId,
    required String startRequestId,
    bool includeAudioResponse = true,
  }) async {
    final response = await apiClient.post<SuggestedConversationResponse>(
      'conversations/start/free-chat/suggested/',
      data: <String, Object?>{
        'topic_id': topicId,
        'tts_accent': ttsAccent,
        'start_request_id': startRequestId,
        'include_audio_response': includeAudioResponse,
      },
      decodeData: SuggestedConversationResponse.fromJson,
    );
    return response.data;
  }

  @override
  Future<MultimodalConversationResponse> startFreeChat({
    String ttsAccent = 'us',
    required String firstMessage,
    String? searchContext,
    String? topic,
    String? conversationDirection,
    String? selectedQuestion,
    bool includeAudioResponse = true,
  }) async {
    final ApiResponse<MultimodalConversationResponse> response = await apiClient
        .post<MultimodalConversationResponse>(
          'conversations/start/free-chat/',
          data: <String, Object?>{
            'first_message': firstMessage,
            'search_context': searchContext,
            'tts_accent': ttsAccent,
            'topic': topic,
            'conversation_direction': conversationDirection,
            'selected_question': selectedQuestion,
            'include_audio_response': includeAudioResponse,
          },
          decodeData: MultimodalConversationResponse.fromJson,
        );
    return response.data;
  }

  @override
  Future<MultimodalConversationResponse> startFreeChatWithAudio({
    String ttsAccent = 'us',
    required ConversationAudioFile audioFile,
    String? searchContext,
    String? topic,
    String? conversationDirection,
    String? selectedQuestion,
    bool includeAudioResponse = true,
  }) async {
    final FormData formData = FormData.fromMap(<String, Object?>{
      'audio_file': MultipartFile.fromBytes(
        audioFile.bytes,
        filename: audioFile.filename,
        contentType: DioMediaType.parse(audioFile.contentType),
      ),
      'search_context': searchContext,
      'tts_accent': ttsAccent,
      'topic': topic,
      'conversation_direction': conversationDirection,
      'selected_question': selectedQuestion,
      'include_audio_response': includeAudioResponse.toString(),
    });
    final ApiResponse<MultimodalConversationResponse> response = await apiClient
        .post<MultimodalConversationResponse>(
          'conversations/start/free-chat/',
          data: formData,
          latencyTrace: audioFile.latencyTrace,
          contentType: Headers.multipartFormDataContentType,
          decodeData: MultimodalConversationResponse.fromJson,
        );
    return response.data;
  }

  @override
  Future<MultimodalConversationResponse> startRoleplay({
    String ttsAccent = 'us',
    required String roleCharacter,
    String? searchContext,
    bool includeAudioResponse = true,
  }) async {
    final ApiResponse<MultimodalConversationResponse> response = await apiClient
        .post<MultimodalConversationResponse>(
          'conversations/start/roleplay/',
          data: <String, Object?>{
            'role_character': roleCharacter,
            'search_context': searchContext,
            'tts_accent': ttsAccent,
            'include_audio_response': includeAudioResponse,
          },
          decodeData: MultimodalConversationResponse.fromJson,
        );
    return response.data;
  }

  @override
  Future<PaginatedMessages> listMessages(
    String conversationId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final ApiResponse<PaginatedMessages> response = await apiClient
        .get<PaginatedMessages>(
          'conversations/$conversationId/messages/',
          diagnosticSource: 'conversation_messages',
          queryParameters: <String, Object?>{'limit': limit, 'offset': offset},
          decodeData: PaginatedMessages.fromJson,
        );
    return response.data;
  }

  @override
  Future<MessageResponse> sendMessage({
    required String conversationId,
    required String message,
  }) async {
    final ApiResponse<MessageResponse> response = await apiClient
        .post<MessageResponse>(
          'conversations/$conversationId/message/',
          data: <String, String>{'message': message},
          decodeData: MessageResponse.fromJson,
        );
    return response.data;
  }

  @override
  Future<MultimodalMessageResponse> sendTextTurn({
    required String conversationId,
    required String text,
    bool includeAudioResponse = true,
  }) async {
    final ApiResponse<MultimodalMessageResponse> response = await apiClient
        .post<MultimodalMessageResponse>(
          'conversations/$conversationId/turn/',
          data: <String, Object?>{
            'text': text,
            'include_audio_response': includeAudioResponse,
          },
          decodeData: MultimodalMessageResponse.fromJson,
        );
    return response.data;
  }

  @override
  Future<MultimodalMessageResponse> sendAudioTurn({
    required String conversationId,
    required ConversationAudioFile audioFile,
    bool includeAudioResponse = true,
  }) async {
    final FormData formData = FormData.fromMap(<String, Object?>{
      'audio_file': MultipartFile.fromBytes(
        audioFile.bytes,
        filename: audioFile.filename,
        contentType: DioMediaType.parse(audioFile.contentType),
      ),
      'include_audio_response': includeAudioResponse.toString(),
    });
    final ApiResponse<MultimodalMessageResponse> response = await apiClient
        .post<MultimodalMessageResponse>(
          'conversations/$conversationId/turn/',
          data: formData,
          latencyTrace: audioFile.latencyTrace,
          contentType: Headers.multipartFormDataContentType,
          decodeData: MultimodalMessageResponse.fromJson,
        );
    return response.data;
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    await apiClient.request<Object?>(
      'conversations/$conversationId/',
      method: 'DELETE',
      decodeData: (Object? value) => value,
    );
  }

  @override
  Future<MultimodalConversationResponse> startFreeChatWithCustomFocus({
    String ttsAccent = 'us',
    required String firstMessage,
    String? searchContext,
    String? topic,
    String? selectedQuestion,
    required String customFocus,
    bool includeAudioResponse = true,
  }) async {
    final ApiResponse<MultimodalConversationResponse> response = await apiClient
        .post<MultimodalConversationResponse>(
          'conversations/start/free-chat/',
          data: <String, Object?>{
            'first_message': firstMessage,
            'search_context': searchContext,
            'tts_accent': ttsAccent,
            'topic': topic,
            'selected_question': selectedQuestion,
            'custom_focus': customFocus,
            'include_audio_response': includeAudioResponse,
          },
          decodeData: MultimodalConversationResponse.fromJson,
        );
    return response.data;
  }

  @override
  Future<MultimodalConversationResponse> startFreeChatWithAudioAndCustomFocus({
    String ttsAccent = 'us',
    required ConversationAudioFile audioFile,
    String? searchContext,
    String? topic,
    String? selectedQuestion,
    required String customFocus,
    bool includeAudioResponse = true,
  }) async {
    final FormData formData = FormData.fromMap(<String, Object?>{
      'audio_file': MultipartFile.fromBytes(
        audioFile.bytes,
        filename: audioFile.filename,
        contentType: DioMediaType.parse(audioFile.contentType),
      ),
      'search_context': searchContext,
      'tts_accent': ttsAccent,
      'topic': topic,
      'selected_question': selectedQuestion,
      'custom_focus': customFocus,
      'include_audio_response': includeAudioResponse.toString(),
    });
    final ApiResponse<MultimodalConversationResponse> response = await apiClient
        .post<MultimodalConversationResponse>(
          'conversations/start/free-chat/',
          data: formData,
          latencyTrace: audioFile.latencyTrace,
          contentType: Headers.multipartFormDataContentType,
          decodeData: MultimodalConversationResponse.fromJson,
        );
    return response.data;
  }
}

final Provider<ConversationRepository> conversationRepositoryProvider =
    Provider<ConversationRepository>((Ref ref) {
      return ApiConversationRepository(ref.watch(apiClientProvider));
    });
