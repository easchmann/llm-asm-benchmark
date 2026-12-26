	.text
	.globl	popcount
	.type	popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts

popcount:
	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %r8
	subq	$4, %r8			# r8 = n - 4 = largest valid vector index
	cmpq	%r8, %rcx
	jg	.Ltail			# n < 4: skip vector loop

	vmovdqa	.Lmask(%rip), %ymm4	# 0x0f in every byte
	vmovdqa	.Llut(%rip), %ymm5	# popcount(nibble) for 0..15
	vpxor	%ymm6, %ymm6, %ymm6	# zero

	.p2align 4
.Lvloop:
	vmovdqu	(%rsi,%rcx,8), %ymm0	# load 4 elements
	vpsrlw	$4, %ymm0, %ymm1
	vpand	%ymm4, %ymm0, %ymm0	# low nibbles
	vpand	%ymm4, %ymm1, %ymm1	# high nibbles
	vpshufb	%ymm0, %ymm5, %ymm2	# popcounts of low nibbles
	vpshufb	%ymm1, %ymm5, %ymm3	# popcounts of high nibbles
	vpaddb	%ymm3, %ymm2, %ymm2	# per-byte popcounts
	vpsadbw	%ymm6, %ymm2, %ymm2	# sum each group of 8 bytes -> per-qword popcounts
	vmovdqu	%ymm2, (%rdx,%rcx,8)	# store 4 results
	addq	$4, %rcx
	cmpq	%r8, %rcx
	jle	.Lvloop

	vzeroupper

	.p2align 4
.Ltail:
	cmpq	%rdi, %rcx
	jge	.Ldone
	movq	(%rsi,%rcx,8), %rax	# v = a[i]
	xorl	%r9d, %r9d		# c = 0
	testq	%rax, %rax
	je	.Lstore
.Lbits:
	leaq	-1(%rax), %r10
	andq	%r10, %rax		# v &= v - 1
	incq	%r9			# c++
	testq	%rax, %rax
	jne	.Lbits
.Lstore:
	movq	%r9, (%rdx,%rcx,8)	# counts[i] = c
	incq	%rcx
	jmp	.Ltail

.Ldone:
	ret
	.size	popcount, .-popcount

	.section .rodata
	.p2align 5
.Lmask:
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
	.quad	0x0f0f0f0f0f0f0f0f
.Llut:
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte	0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

	.section .note.GNU-stack,"",@progbits
