# void scal(long n, double a, double *x)
# rdi = n, xmm0 = a, rsi = x
# Computes x[i] *= a for all i in [0, n).

	.text
	.globl scal
scal:
	# rax = n & -4  -> number of elements processed in vector part
	movq	%rdi, %rax
	andq	$-4, %rax

	# rcx = element index i = 0
	xorl	%ecx, %ecx

	# ymm0 = broadcast a into 4 lanes (lower xmm0 already holds a)
	vbroadcastsd	%xmm0, %ymm0

	# ---- vector loop: process 4 doubles at a time ----
	vl:
	cmpq	%rax, %rcx
	jae	scalar
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	vl

	# ---- scalar loop: process remaining 0-3 doubles ----
scalar:
	cmpq	%rdi, %rcx
	jae	done
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	jmp	scalar

done:
	vzeroupper
	ret
