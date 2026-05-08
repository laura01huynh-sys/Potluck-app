import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants.dart';
import '../../../models/review.dart';

class CommunityReviewWidget extends StatefulWidget {
  final CommunityReview review;
  final VoidCallback onLike;
  final bool isLiked;
  final Function(String)? onReply;
  final bool expanded;
  final VoidCallback? onExpand;

  const CommunityReviewWidget({
    super.key,
    required this.review,
    required this.onLike,
    this.isLiked = false,
    this.onReply,
    this.expanded = false,
    this.onExpand,
  });

  @override
  State<CommunityReviewWidget> createState() => _CommunityReviewWidgetState();
}

class _CommunityReviewWidgetState extends State<CommunityReviewWidget> {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: kSageGreen.withOpacity(0.2),
                backgroundImage: widget.review.userAvatarUrl != null
                    ? NetworkImage(widget.review.userAvatarUrl!)
                    : null,
                child: widget.review.userAvatarUrl == null
                    ? Text(
                        widget.review.userName[0].toUpperCase(),
                        style: const TextStyle(
                          color: kSageGreen,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.review.userName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: kDeepForestGreen,
                      ),
                    ),
                    Row(
                      children: [
                        ...List.generate(5, (index) {
                          return Icon(
                            index < widget.review.rating
                                ? Icons.star
                                : Icons.star_border,
                            size: 14,
                            color: kMutedGold,
                          );
                        }),
                        const SizedBox(width: 8),
                        Text(
                          DateFormat.yMMMd().format(widget.review.createdDate),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onLike,
                icon: Icon(
                  widget.isLiked ? Icons.favorite : Icons.favorite_border,
                  size: 20,
                  color: widget.isLiked ? kSoftTerracotta : Colors.grey,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (widget.review.imageUrl != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                widget.review.imageUrl!,
                width: double.infinity,
                height: 200,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            widget.review.comment,
            style: const TextStyle(height: 1.5, color: kDeepForestGreen),
          ),
          if (widget.review.replies.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 32),
              child: Column(
                children: widget.review.replies.map((reply) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.subdirectory_arrow_right,
                          size: 16,
                          color: Colors.grey,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: const TextStyle(
                                fontSize: 13,
                                color: kDeepForestGreen,
                                height: 1.4,
                              ),
                              children: [
                                TextSpan(
                                  text: '${reply.userName} ',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                TextSpan(text: reply.comment),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
