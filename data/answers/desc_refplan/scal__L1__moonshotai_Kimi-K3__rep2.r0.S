	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   n in %rdi, a in %xmm0, x in %rsi
#   %rcx = i, %rax = n & -4 (end of vector part)
#   %ymm0 = broadcast of a, %ymm1/%xmm1 = temporary

scal:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to a multiple of 4
	vbroadcastsd %xmm0, %ymm0	# ymm0 = (a, a, a, a)
	xorl	%ecx, %ecx		# i = 0

	# Vector part: process 4 doubles at a time
.Lvec:
	cmpq	%rax, %rcx
	jae	.Ltail
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	# multiply by a
	vmovupd	%ymm1, (%rsi,%rcx,8)	# store back
	addq	$4, %rcx
	jmp	.Lvec

	# Scalar part: remaining 0-3 elements
.Ltail:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1	# multiply by a
	vmovsd	%xmm1, (%rsi,%rcx,8)	# store back
	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
