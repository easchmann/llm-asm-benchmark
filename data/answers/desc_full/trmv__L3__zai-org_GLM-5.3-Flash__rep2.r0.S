# trmv.S
# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y = L * x, where L is an n x n lower triangular matrix
# stored row-major (element (i,j) at L[i*n + j], only j <= i used).
#
# y[i] = sum_{j=0..i} L[i][j] * x[j]
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX (no AVX-512, no FMA). No calls, no callee-saved registers used.

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	testq	%rdi, %rdi
	jle	.Lret			# defensive: n <= 0 -> nothing to do

	movq	%rdi, %r11		# row stride in bytes = n * sizeof(double)
	shlq	$3, %r11
	xorl	%r8d, %r8d		# i = 0 (row index)

.Lrow:
	leaq	1(%r8), %r9		# m = i + 1 : number of elements of this row to use
	xorl	%r10d, %r10d		# r10 = byte offset within row / within x

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulators (one per 4-wide chunk slot)
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar remainder accumulator

	movq	%r9, %rax
	shrq	$4, %rax		# number of full 16-element blocks
	jz	.Lrem4

.Lblk16:
	vmovupd	0(%rsi,%r10), %ymm4	# L row elements  j..j+3
	vmovupd	0(%rdx,%r10), %ymm5	# x elements      j..j+3
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%r10), %ymm4
	vmovupd	32(%rdx,%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi,%r10), %ymm4
	vmovupd	64(%rdx,%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi,%r10), %ymm4
	vmovupd	96(%rdx,%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %r10
	decq	%rax
	jne	.Lblk16

.Lrem4:
	movq	%r10, %rax
	shrq	$3, %rax		# elements consumed by the 16-blocks
	negq	%rax
	addq	%r9, %rax		# rax = remaining elements (m - consumed)
	testq	%rax, %rax
	jz	.Lhadd

.Lblk4:
	cmpq	$4, %rax
	jb	.Ltail
	vmovupd	(%rsi,%r10), %ymm4
	vmovupd	(%rdx,%r10), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %r10
	subq	$4, %rax		# only executed when rax >= 4, so rax stays valid
	jmp	.Lblk4

.Ltail:
	testq	%rax, %rax		# 1..3 elements left
	jz	.Lhadd
.Lscal:
	vmovsd	(%rsi,%r10), %xmm4
	vmulsd	(%rdx,%r10), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm6, %xmm6
	addq	$8, %r10
	decq	%rax
	jne	.Lscal

.Lhadd:
	# horizontal reduction of the four 4-wide accumulators
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	# both lanes hold the full sum
	vaddsd	%xmm6, %xmm0, %xmm0	# fold scalar remainder
	vmovsd	%xmm0, (%rcx)		# y[i] = result

	addq	$8, %rcx		# advance y
	addq	%r11, %rsi		# advance to next row of L
	incq	%r8			# i++
	cmpq	%rdi, %r8
	jb	.Lrow
.Lret:
	ret
	.size	trmv, .-trmv
