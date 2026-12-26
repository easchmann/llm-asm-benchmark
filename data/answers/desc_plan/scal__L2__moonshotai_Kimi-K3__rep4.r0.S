	.text
	.globl	scal
	.type	scal, @function

# void scal(long n, double a, double *x)
#   rdi = n, xmm0 = a, rsi = x
scal:
	# Broadcast a into all four lanes: ymm0 = [a, a, a, a]
	vbroadcastsd	%xmm0, %ymm0

	# rax = LB = (n & -4) * 8, the byte limit of the 4-wide main loop
	movq	%rdi, %rax
	andq	$-4, %rax		# NV = n & -4 (n rounded down to mult of 4)
	shlq	$3, %rax		# LB = NV * 8 bytes

	# rdx = NT = n & 3, the number of tail elements (0..3)
	movq	%rdi, %rdx
	andq	$3, %rdx

	# rcx = running byte offset into x
	xorl	%ecx, %ecx

	# Pre-check: skip main loop if n < 4 (LB == 0)
	cmpq	%rax, %rcx
	jae	.Ltail2

	# Main loop: 4 doubles (32 bytes) per iteration
.Lloop4:
	vmovupd	(%rsi,%rcx), %ymm1	# load  x[i..i+3]
	vmulpd	%ymm0, %ymm1, %ymm1	#       x[i..i+3] * a
	vmovupd	%ymm1, (%rsi,%rcx)	# store x[i..i+3]
	addq	$32, %rcx
	cmpq	%rax, %rcx
	jb	.Lloop4

	# Tail element pair (NT is 2 or 3)
.Ltail2:
	testq	$2, %rdx
	je	.Ltail1
	vmovupd	(%rsi,%rcx), %xmm1	# load  2 doubles
	vmulpd	%xmm0, %xmm1, %xmm1	# low 128 bits of xmm0 = [a, a]
	vmovupd	%xmm1, (%rsi,%rcx)	# store 2 doubles
	addq	$16, %rcx

	# Tail single element (NT is 1 or 3)
.Ltail1:
	testq	$1, %rdx
	je	.Ldone
	vmovsd	(%rsi,%rcx), %xmm1	# load  1 double
	vmulsd	%xmm0, %xmm1, %xmm1	# low lane of xmm0 = a
	vmovsd	%xmm1, (%rsi,%rcx)	# store 1 double

.Ldone:
	vzeroupper			# clear dirty upper YMM state for SSE callers
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
