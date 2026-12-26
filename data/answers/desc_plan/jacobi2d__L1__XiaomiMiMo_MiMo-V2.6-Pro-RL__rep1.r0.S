	.file	"jacobi2d.S"

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *   (System V AMD64, matrices are n x n, row major, unit stride 8 bytes,
 *    row stride S = 8*n bytes)
 *
 * repeat tsteps times:
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for 1 <= i,j <= n-2.  Border rows/columns are only read, never written.
 *
 * Two AVX sweeps per time step (each one reads the grid it does not write),
 * 4 doubles per ymm vector, scalar tail for the last (n-2) & 3 columns.
 */

	.section	.rodata
	.align	8
.LC0:
	.double	0.2

	.text

	# ------------------------------------------------------------------
	# sweep_one SRC, DST:
	#   compute DST[i][j] = 0.2*(SRC[i][j] + SRC[i][j-1] + SRC[i][j+1]
	#                           + SRC[i+1][j] + SRC[i-1][j])
	#   for all interior points (1 <= i,j <= n-2).
	#
	# Permanent registers used on entry:
	#   %rbx = S      (row stride, bytes)
	#   %r8  = n-2    (number of interior rows)
	#   %r9  = nvec   = (n-2) >> 2   (vector chunks per row)
	#   %r10 = JLAST  = 8*(n-2)      (byte offset of last interior column)
	#   %ymm15 = 0.2 broadcast into all four 64-bit lanes
	#
	# Scratch: %r11, %rax, %rsi, %r12-%r15, %ymm0/%xmm0.
	# Modular accumulation order matches the C expression:
	#   centre, left, right, down(i+1), up(i-1).
	# ------------------------------------------------------------------
	.macro	sweep_one SRC, DST
	movq	\SRC, %r12		# up row   (i-1) = grid row 0
	leaq	(\SRC, %rbx), %r13	# centre row  (i) = grid row 1
	leaq	(\SRC, %rbx, 2), %r14	# down row (i+1) = grid row 2
	leaq	(\DST, %rbx), %r15	# destination row = grid row 1
	movq	%r8, %r11		# interior rows remaining

5:	movq	%r9, %rsi		# vector chunks remaining
	movq	$8, %rax		# byte offset of column j = 1
	testq	%rsi, %rsi		# no vector chunk? -> tail
	jz	2f

1:	vmovupd	(%r13, %rax), %ymm0		# src[i][j .. j+3]
	vaddpd	-8(%r13, %rax), %ymm0, %ymm0	# + src[i][j-1 .. j+2]
	vaddpd	8(%r13, %rax), %ymm0, %ymm0	# + src[i][j+1 .. j+4]
	vaddpd	(%r14, %rax), %ymm0, %ymm0	# + src[i+1][j .. j+3]
	vaddpd	(%r12, %rax), %ymm0, %ymm0	# + src[i-1][j .. j+3]
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15, %rax)		# dst[i][j .. j+3]
	addq	$32, %rax
	decq	%rsi
	jnz	1b

2:	cmpq	%r10, %rax		# empty tail? (n-2 a multiple of 4)
	ja	4f
3:	vmovsd	(%r13, %rax), %xmm0
	vaddsd	-8(%r13, %rax), %xmm0, %xmm0
	vaddsd	8(%r13, %rax), %xmm0, %xmm0
	vaddsd	(%r14, %rax), %xmm0, %xmm0
	vaddsd	(%r12, %rax), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15, %rax)
	addq	$8, %rax
	cmpq	%r10, %rax
	jbe	3b

4:	addq	%rbx, %r12		# next interior row
	addq	%rbx, %r13
	addq	%rbx, %r14
	addq	%rbx, %r15
	decq	%r11
	jnz	5b
	.endm

	.p2align 4
	.globl	jacobi2d
	.type	jacobi2d, @function
jacobi2d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	cmpq	$3, %rsi		# n < 3 -> no interior -> nothing to do
	jl	.Ldone
	testq	%rdi, %rdi		# tsteps <= 0 -> nothing to do
	jle	.Ldone

	leaq	(,%rsi,8), %rbx		# %rbx  = S = 8*n
	leaq	-2(%rsi), %r8		# %r8   = n-2
	movq	%r8, %r9
	shrq	$2, %r9			# %r9   = nvec = (n-2) >> 2
	leaq	(,%r8,8), %r10		# %r10  = JLAST = 8*(n-2)

	vbroadcastsd	.LC0(%rip), %ymm15	# 0.2 in all four lanes

.Ltstep:
	sweep_one %rdx, %rcx		# A -> B
	sweep_one %rcx, %rdx		# B -> A
	decq	%rdi
	jnz	.Ltstep

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi2d, .-jacobi2d

	.section	.note.GNU-stack,"",@progbits
