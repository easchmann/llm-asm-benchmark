	.text
	.globl	scal
	.type	scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	testq	%rdi, %rdi
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm1		# ymm1 = [a,a,a,a]
	xorq	%rax, %rax			# index i = 0

	movq	%rdi, %rdx
	andq	$-16, %rdx			# n16 = n & ~15
	jz	.L4check

.L16:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmulpd	64(%rsi,%rax,8), %ymm1, %ymm4
	vmulpd	96(%rsi,%rax,8), %ymm1, %ymm5
	vmovupd	%ymm2, (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	vmovupd	%ymm4, 64(%rsi,%rax,8)
	vmovupd	%ymm5, 96(%rsi,%rax,8)
	addq	$16, %rax
	cmpq	%rdx, %rax
	jb	.L16

.L4check:
	movq	%rdi, %rdx
	andq	$-4, %rdx			# n4 = n & ~3
	cmpq	%rdx, %rax
	jae	.L1check

.L4:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	cmpq	%rdx, %rax
	jb	.L4

.L1check:
	cmpq	%rdi, %rax
	jae	.Lend

.L1:
	vmulsd	(%rsi,%rax,8), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.L1

.Lend:
	vzeroupper
.Ldone:
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
