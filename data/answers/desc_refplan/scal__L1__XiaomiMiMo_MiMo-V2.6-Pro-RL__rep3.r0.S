# void scal(long n, double a, double *x)
#
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# x[i] <- a * x[i]  for i = 0 .. n-1

	.text
	.globl scal
	.type scal, @function
scal:
	# ymm0 <- [a, a, a, a]; the low lane stays a for the scalar tail
	vbroadcastsd	%xmm0, %ymm0

	# rax <- number of elements processed by the 4-wide vector loop
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%ecx, %ecx		# i = 0
	cmpq	%rax, %rcx
	jae	.Lscalar

	.p2align 4,,15
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1	# unaligned load of x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)	# unaligned store back
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone

	.p2align 4,,15
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
