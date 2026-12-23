/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * y = alpha * A * x + beta * B * x
 *
 * System V AMD64:  n=%rdi  alpha=%xmm0  beta=%xmm1  A=%rsi  B=%rdx
 *                  tmp=%rcx  x=%r8  y=%r9
 *
 * tmp holds the intermediate vector A*x.
 */

	.text

/*
 * dot_row row:
 *   row pointer in %r10, x base in %r14, n in %r12 (n >= 1).
 *   Result (double) is left in %xmm4[0].
 *   Scratch: %rax, %r11, %ymm2/3/6/7, %ymm4/5, %xmm8.
 *   Rows of A/B are contiguous, so the row is read exactly n doubles,
 *   and x is read exactly n doubles (never past either array).
 */
	.macro	dot_row	row
	vxorpd	%ymm4, %ymm4, %ymm4		# accumulators vec 0
	vxorpd	%ymm5, %ymm5, %ymm5		# accumulators vec 1
	vxorpd	%xmm8, %xmm8, %xmm8		# scalar tail accumulator

	movq	%r12, %r11
	shrq	$3, %r11			# k = n >> 3  (8 doubles / iter)
	xorl	%eax, %eax			# j = 0
	testq	%r11, %r11
	jz	.Lwide_done\@

.Lwide\@:
	vmovupd	(\row,%rax,8), %ymm2
	vmovupd	32(\row,%rax,8), %ymm3
	vmovupd	(%r14,%rax,8), %ymm6
	vmovupd	32(%r14,%rax,8), %ymm7
	vmulpd	%ymm6, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm5, %ymm5
	addq	$8, %rax
	decq	%r11
	jnz	.Lwide\@
.Lwide_done\@:

	testq	$4, %r12			# one 4-wide step if n & 4
	jz	.Lfour_done\@
	vmovupd	(\row,%rax,8), %ymm2
	vmovupd	(%r14,%rax,8), %ymm6
	vmulpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	addq	$4, %rax
.Lfour_done\@:

	movq	%r12, %r11
	andq	$3, %r11			# scalar tail: n & 3 elements
	jz	.Lscalar_done\@
.Lscalar\@:
	vmovsd	(\row,%rax,8), %xmm2
	vmovsd	(%r14,%rax,8), %xmm6
	vmulsd	%xmm6, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm8, %xmm8		# tail acc kept in xmm8 so that
	addq	$1, %rax			# ymm4 lanes are not clobbered
	decq	%r11
	jnz	.Lscalar\@
.Lscalar_done\@:

	/* horizontal reduction of the 4 lane sums + scalar tail */
	vaddpd	%ymm5, %ymm4, %ymm4
	vextractf128	$1, %ymm4, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4		# 2 pairs
	vpermilpd	$1, %xmm4, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4		# full vector sum in lane 0
	vaddsd	%xmm8, %xmm4, %xmm4		# plus tail
	.endm


	.p2align 4
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdi, %r12			# r12 = n
	leaq	(,%rdi,8), %r13			# r13 = 8*n = row stride in bytes
	movq	%r8, %r14			# r14 = x (never moves)

	/* ---------- stage 1: tmp[i] = A[i][:] . x ---------- */
	movq	%rsi, %r10			# row pointer starts at A
	xorl	%ebx, %ebx			# i = 0
.Lrow1:
	dot_row	%r10
	vmovsd	%xmm4, (%rcx,%rbx,8)		# tmp[i] = sum
	addq	%r13, %r10			# next row
	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Lrow1

	/* ---------- stage 2: y[i] = alpha*tmp[i] + beta*(B[i][:].x) ---------- */
	movq	%rdx, %r10			# row pointer starts at B
	xorl	%ebx, %ebx			# i = 0
.Lrow2:
	dot_row	%r10				# s = B[i][:] . x  in %xmm4[0]
	vmulsd	%xmm1, %xmm4, %xmm4		# beta * s
	vmovsd	(%rcx,%rbx,8), %xmm2		# tmp[i]
	vmulsd	%xmm0, %xmm2, %xmm2		# alpha * tmp[i]
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%rbx,8)		# y[i]
	addq	%r13, %r10			# next row
	addq	$1, %rbx
	cmpq	%r12, %rbx
	jl	.Lrow2

	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
