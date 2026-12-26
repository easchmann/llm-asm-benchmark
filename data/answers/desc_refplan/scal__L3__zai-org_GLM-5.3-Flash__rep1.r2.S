# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
# System V AMD64: n -> %rdi, a -> %xmm0, x -> %rsi

	.text
	.globl	scal
	.type	scal, @function
scal:
	# %rax = n & -4  (count of elements handled by the vector loop)
	movq	%rdi, %rax
	andq	$-4, %rax
	# %rcx = 0 (element index)
	xorl	%ecx, %ecx
	# When %rax == 0, skip the vector loop entirely
	testq	%rax, %rax
	je	.Lscalar

	# %ymm0 = {a, a, a, a}  (low lane still holds a for the tail)
	vbroadcastsd	%xmm0, %ymm0
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

.Lscalar:
	# Tail: elements %rcx .. n-1, one at a time
	cmpq	%rdi, %rcx
	jae	.Ldone
.Ltail:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
