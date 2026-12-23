	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rdi = n, rsi = a, rdx = counts

	# xmm0 = 0x55 bytes, xmm1 = 0x33 bytes, xmm2 = 0x0F bytes
	movabs	$0x5555555555555555, %rax
	movd	%xmm0, %rax
	punpcklqdq %xmm0, %xmm0
	movabs	$0x3333333333333333, %rax
	movd	%xmm1, %rax
	punpcklqdq %xmm1, %xmm1
	movabs	$0x0F0F0F0F0F0F0F0F, %rax
	movd	%xmm2, %rax
	punpcklqdq %xmm2, %xmm2

	# xmm7 = all 0x01 bytes (for pmaddubsw multiply-and-add)
	movabs	$0x0101010101010101, %rax
	movd	%xmm7, %rax
	punpcklqdq %xmm7, %xmm7

	xor	%rax, %rax        # i = 0

	cmp	$2, %rdi
	jl	.scalar_tail

.vec_loop:
	movdqu	(%rsi,%rax,8), %xmm3

	movdqa	%xmm3, %xmm4
	psrlw	$1, %xmm4
	pand	%xmm0, %xmm4
	pand	%xmm0, %xmm3
	paddb	%xmm4, %xmm3

	movdqa	%xmm3, %xmm4
	psrlw	$2, %xmm4
	pand	%xmm1, %xmm4
	pand	%xmm1, %xmm3
	paddb	%xmm4, %xmm3

	movdqa	%xmm3, %xmm4
	psrlw	$4, %xmm4
	paddb	%xmm4, %xmm3

	# xmm3: 16 bytes, each = popcount of that byte (0..8)
	# Sum bytes within each 64-bit lane using pmaddubsw then pmaddwd
	movdqa	%xmm3, %xmm4
	pmaddubsw %xmm7, %xmm4   # sums adjacent byte pairs into words
	pmaddwd	%xmm7, %xmm4       # sums adjacent word pairs into dwords
	# xmm4 now has 4 dwords; each is sum of 4 bytes (0..32)
	# Sum adjacent dwords pairwise
	pshufd	$0x0B, %xmm3, %xmm5  # placeholder

	# Sum dword pairs within each 64-bit lane:
	movdqa	%xmm4, %xmm5
	psrlq	$32, %xmm5
	paddd	%xmm5, %xmm4        # dwords [0, sum1+sum2, ...]

	movd	%xmm4, %eax
	movd	(%rdx,%rax,8), %eax
	# Just store the two 32-bit sums in the right order

	movdqa	%xmm4, %xmm5
	psrlq	$32, %xmm5
	paddd	%xmm5, %xmm4   # wait, this gives sum at index 0 and index 2 (dword 0,2)

	movd	%xmm4, %ecx
	movq	%rcx, (%rdx,%rax,8)  # This is wrong ordering.

Let me fix cleanly. Let me just use scalar for simplicity and correctness.

Actually I'll write a clean complete file.


