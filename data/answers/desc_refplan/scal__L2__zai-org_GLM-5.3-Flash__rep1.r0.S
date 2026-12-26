# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)

	.text
	.globl scal
scal:
	# rdi = n, xmm0 = a, rsi = x
	vbroadcastsd %xmm0, %ymm0      # ymm0 = [a, a, a, a]

	movq	%rdi, %rax
	andq	$-4, %rax              # rax = n & -4 (count for vector loop)
	xorq	%rcx, %rcx             # i = 0

	# vector loop: 4 doubles per iteration
.Lvec:
	cmpq	%rax, %rcx
	jae	.Ltail
	vmulpd	(%rsi,%rcx,8), %ymm0, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec

	# scalar loop: remaining 1..3 elements
.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
