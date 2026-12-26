	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts

	movabs	$0x5555555555555555, %rax
	movq	%rax, %xmm0
	pshufd	$0x44, %xmm0, %xmm0

	movabs	$0x3333333333333333, %rax
	movq	%rax, %xmm1
	pshufd	$0x44, %xmm1, %xmm1

	movabs	$0x0F0F0F0F0F0F0F0F, %rax
	movq	%rax, %xmm2
	pshufd	$0x44, %xmm2, %xmm2

	movabs	$0x0101010101010101, %rax
	movq	%rax, %xmm3
	pshufd	$0x44, %xmm3, %xmm3

	xor	%rax, %rax
	mov	%rdi, %rcx
	and	$-2, %rcx		# rcx = n & ~1 (loop bound, multiple of 2)

	cmp	%rcx, %rax
	je	.scalar_tail

.vec_loop:
	movdqu	(%rsi,%rax,8), %xmm4
	movdqa	%xmm4, %xmm5
	psrlq	$1, %xmm5
	pand	%xmm0, %xmm5
	pand	%xmm0, %xmm4
	paddb	%xmm5, %xmm4

	movdqa	%xmm4, %xmm5
	psrlq	$2, %xmm5
	pand	%xmm1, %xmm5
	pand	%xmm1, %xmm4
	paddb	%xmm5, %xmm4

	movdqa	%xmm4, %xmm5
	psrlq	$4, %xmm5
	paddb	%xmm5, %xmm4

	# xmm4: byte-wise popcounts (0..8)
	# Sum the 8 bytes of each 64-bit lane into a 32-bit value.
	movdqa	%xmm4, %xmm5
	pmaddubsw %xmm3, %xmm5	# 4 words: sum of adjacent byte pairs
	pmaddwd	%xmm3, %xmm5	# 2 dwords: sum of 4 bytes each
	# add the two dwords in each 64-bit lane
	movdqa	%xmm5, %xmm6
	psrlq	$32, %xmm6
	paddd	%xmm6, %xmm5
	# xmm5 dwords 0 and 2 hold the two popcounts (as 32-bit values in low half of each qword)

	movq	%xmm5, %rcx
	movdqa	%xmm5, %xmm6
	psrldq	$8, %xmm6
	movd	%xmm6, %r8d

	movq	%rcx, (%rdx,%rax,8)
	movq	%r8, 8(%rdx,%rax,8)

	add	$2, %rax
	cmp	%rcx, %rax        # placeholder - will recompute loop bound
	# (see below)

	# Actually we must compare against the saved loop limit; recompute:
	# (rcx was overwritten; use rdi-based bound again)

	mov	%rdi, %r9
	and	$-2, %r9
	cmp	%r9, %rax
	jb	.vec_loop

.scalar_tail:
	cmp	%rdi, %rax
	jae	.done

.scalar_loop:
	mov	(%rsi,%rax,8), %r8
	# classic popcount on 64-bit value in r8
	mov	%r8, %r9
	shr	$1, %r9
	movabs	$0x5555555555555555, %r10
	and	%r10, %r9
	sub	%r9, %r8
	movabs	$0x3333333333333333, %r9
	mov	%r8, %r10
	shr	$2, %r10
	and	%r9, %r10
	and	%r9, %r8
	add	%r10, %r8
	mov	%r8, %r9
	shr	$4, %r9
	add	%r9, %r8
	movabs	$0x0F0F0F0F0F0F0F0F, %r9
	and	%r9, %r8
	movabs	$0x0101010101010101, %r9
	imulq	%r9, %r8
	shr	$56, %r8
	movq	%r8, (%rdx,%rax,8)
	inc	%rax
	cmp	%rdi, %rax
	jb	.scalar_loop

.done:
	ret
