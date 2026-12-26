# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64:
#   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
#
# Per time step:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
# Boundaries (index 0 and n-1) are never written.
#
# Uses AVX (256-bit, 4 doubles/iter) + scalar tail.  No calls,
# no callee-saved registers touched, no stack usage.

	.text

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.LCthree:
	.double	3.0

	.text

# ---------------------------------------------------------------------------
# One full Jacobi sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3,
# i = 1 .. n-2.  Clobbers %rax, %r8, %r9, %ymm1-%ymm3.
# Invariants: %r10 = V = (n-2)/4, %r11 = R = (n-2)&3, %ymm0 = 3.0 x4.
# ---------------------------------------------------------------------------
.macro JACOBI_SWEEP src dst
	movl	$1, %eax			# i = 1
	movq	%r10, %r8			# r8 = V vector iterations
	testq	%r8, %r8
	je	2f
	.p2align 4
1:						# --- vector loop: 4 doubles/iter ---
	vmovupd	-8(\src,%rax,8), %ymm1		# left   = src[i-1 .. i+2]
	vmovupd	0(\src,%rax,8), %ymm2		# center = src[i   .. i+3]
	vmovupd	8(\src,%rax,8), %ymm3		# right  = src[i+1 .. i+4]
	vaddpd	%ymm2, %ymm1, %ymm1		# left + center      (C order)
	vaddpd	%ymm3, %ymm1, %ymm1		# + right
	vdivpd	%ymm0, %ymm1, %ymm1		# / 3.0
	vmovupd	%ymm1, 0(\dst,%rax,8)		# dst[i .. i+3]
	addq	$4, %rax
	subq	$1, %r8
	jne	1b
2:
	movq	%r11, %r9			# r9 = R scalar remainder (0..3)
	testq	%r9, %r9
	je	4f
	.p2align 4
3:						# --- scalar tail ---
	vmovsd	-8(\src,%rax,8), %xmm1		# left
	vaddsd	0(\src,%rax,8), %xmm1, %xmm1	# left + center  (C order)
	vaddsd	8(\src,%rax,8), %xmm1, %xmm1	# + right
	vdivsd	%xmm0, %xmm1, %xmm1		# / 3.0
	vmovsd	%xmm1, 0(\dst,%rax,8)
	addq	$1, %rax
	subq	$1, %r9
	jne	3b
4:
.endm

	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	testq	%rdi, %rdi
	jle	.Ldone				# tsteps <= 0: no-op
	cmpq	$3, %rsi
	jb	.Ldone				# n < 3: no interior points

	vbroadcastsd .LCthree(%rip), %ymm0	# ymm0 = {3.0, 3.0, 3.0, 3.0}

	leaq	-2(%rsi), %rax			# M = n - 2 interior elements
	movq	%rax, %r10
	shrq	$2, %r10			# V = M / 4   (vector iters/sweep)
	andq	$3, %rax
	movq	%rax, %r11			# R = M % 4   (tail elems/sweep)

	.p2align 4
.Lstep:
	JACOBI_SWEEP %rdx, %rcx			# B from A
	JACOBI_SWEEP %rcx, %rdx			# A from B

	subq	$1, %rdi
	jne	.Lstep

.Ldone:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.note.GNU-stack,"",@progbits
