	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts

	# Build broadcast constants
	movabs	$0x5555555555555555, %rax
	movd	%rax, %xmm0
	pshufd	$0x44, %xmm0, %xmm0

	movabs	$0x3333333333333333, %rax
	movd	%rax, %xmm1
	pshufd	$0x44, %xmm1, %xmm1

	movabs	$0x0F0F0F0F0F0F0F0F, %rax
	movd	%rax, %xmm2
	pshufd	$0x44, %xmm2, %xmm2

	movabs	$0x0101010101010101, %rax
	movd	%rax, %xmm3
	pshufd	$0x44, %xmm3, %xmm3

	xor	%rax, %rax		# i = 0

	# Loop bound for vector portion (even count)
	mov	%rdi, %r10
	and	$-2, %r10
	test	%r10, %r10
	jz	.scalar_init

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

	# xmm4 has byte-wise popcounts
	# Sum 8 bytes per qword into a single 64-bit result per qword
	movdqa	%xmm4, %xmm5
	pmaddubsw %xmm3, %xmm5		# words: sum of byte pairs (0..16)
	pmaddwd	%xmm3, %xmm5		# dwords: sum of word pairs (0..64)
	# Now xmm5 has two dwords: sum of low 4 bytes, sum of high 4 bytes in each qword
	# Need to sum those two dwords within each qword
	movdqa	%xmm5, %xmm6
	psrlq	$32, %xmm6		# shift upper dword into lower position of each qword
	paddd	%xmm6, %xmm5		# now low dword of each qword = total popcount

	# Extract the two results
	pextrd	$0, %xmm5, %r8d		# popcount of a[i]
	movq	%xmm5, %r9
	shr	$32, %r9		# popcount of a[i+1]

	movq	%r8, (%rdx,%rax,8)
	movq	%r9, 8(%rdx,%rax,8)

	add	$2, %rax
	cmp	%r10, %rax
	jb	.vec_loop

.scalar_init:
	cmp	%rdi, %rax
	jae	.done

.scalar_loop:
	mov	(%rsi,%rax,8), %r8
	mov	%r8, %r9
	shr	$1, %r9
	movabs	$0x5555555555555555, %r10
	and	%r10, %r9
	sub	%r9, %r8

	mov	%r8, %r9
	shr	$2, %r9
	movabs	$0x3333333333333333, %r10
	and	%r10, %r9
	and	%r10, %r8
	add	%r9, %r8

	mov	%r8, %r9
	shr	$4, %r9
	add	%r9, %r8

	movabs	$0x0F0F0F0F0F0F0F0F, %r9
	and	%r9, %r8

	movabs	$0x0101010101010101, %r9
	imul	%r9, %r8
	shr	$56, %r8

	movq	%r8, (%rdx,%rax,8)
	inc	%rax
	cmp	%rdi, %rax
	jb	.scalar_loop

.done:
	ret
