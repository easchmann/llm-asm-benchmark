	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   n    -> rdi
#   a    -> xmm0
#   x    -> rsi
#   rcx  -> element index i
#   rax  -> n & -4 (end of vector part)
#   ymm0 -> a broadcast to 4 lanes
#   ymm1 -> temporary

scal:
	vbroadcastsd	%xmm0, %ymm0		# ymm0 = {a, a, a, a} (AVX2)

	movq	%rdi, %rax
	andq	$-4, %rax			# rax = n & -4

	xorl	%ecx, %ecx			# i = 0
	jmp	.Lvec_check

	.p2align	4
.Lvec_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1		# load x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1		# multiply by a
	vmovupd	%ymm1, (%rsi,%rcx,8)		# store x[i..i+3]
	addq	$4, %rcx
.Lvec_check:
	cmpq	%rax, %rcx
	jb	.Lvec_loop			# while (i < n & -4)

	jmp	.Lscal_check

	.p2align	4
.Lscal_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1		# load x[i]
	vmulsd	%xmm0, %xmm1, %xmm1		# multiply by a (low lane)
	vmovsd	%xmm1, (%rsi,%rcx,8)		# store x[i]
	addq	$1, %rcx
.Lscal_check:
	cmpq	%rdi, %rcx
	jb	.Lscal_loop			# while (i < n)

	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
