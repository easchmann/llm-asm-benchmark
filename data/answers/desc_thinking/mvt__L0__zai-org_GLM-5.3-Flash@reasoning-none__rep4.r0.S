# ---------------------------------------------------------------------------
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#     for (i = 0..n-1) for (j = 0..n-1)
#         x1[i] = x1[i] + A[i*n + j] * y_1[j];
#     for (i = 0..n-1) for (j = 0..n-1)
#         x2[i] = x2[i] + A[j*n + i] * y_2[j];
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI:
#     rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Floating point note: every output keeps the exact accumulation order of
# the C loops (one rounded mul + add per element, added to the initial
# value first).  This is exact regardless of test data.
#
#   x2 part: true AVX vectorisation across i (8 lanes); within a lane the
#            products arrive in increasing j order, so rounding matches.
#   x1 part: A is accessed row-wise, so lanes would have to be different j
#            (that would reorder sums) or strided.  Instead 4 rows of x1
#            are processed together with 4 independent scalar chains,
#            each in strict j order - same idea as an unrolled dot loop.
#
# Uses only AVX (VEX) encodings; no AVX2, no FMA, no AVX-512, no calls.
# ---------------------------------------------------------------------------

	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function

mvt:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %rbx			# rbx = n
	mov	%r9,  %rbp			# rbp = &A[0][0]
	mov	%rcx, %r12			# r12 = &y_1[0]
	mov	%r8,  %r13			# r13 = &y_2[0]
	mov	%rdx, %r14			# r14 = &x2[0]
	mov	%rsi, %rdi			# rdi = &x1[0] (rdi free now)
	mov	%rbx, %rax
	shl	$3, %rax
	mov	%rax, %r15			# r15 = n*8 = A row stride in bytes

/* ---------------------------------------------------------------------
 * Part 1:  x1[i] += sum_j A[i*n + j] * y_1[j]
 * Process 4 rows at a time (i, i+1, i+2, i+3) sharing one y_1 load per j;
 * each row keeps its own strict left-to-right accumulation chain.
 * ------------------------------------------------------------------ */
	mov	%rbx, %r8
	shr	$2, %r8				# number of full 4-row groups
	test	%r8, %r8
	jz	.Lr1_single_setup
.Lr1_group:
	mov	%rsi, %rax			# (rsi - rdi) = i0 * 8 bytes
	sub	%rdi, %rax
	imul	%rbx, %rax			# i0 * n * 8
	add	%rbp, %rax			# &A[i0][0]
	mov	%rax, %r11			# p0 = A row i0
	lea	(%r11, %r15), %rdx		# p1 = A row i0+1
	lea	(%rdx, %r15), %rcx		# p2 = A row i0+2
	lea	(%rcx, %r15), %r9		# p3 = A row i0+3
	mov	%r12, %r10			# running pointer into y_1
	vmovsd	(%rsi), %xmm0			# chains start with x1[i0] ...
	vmovsd	8(%rsi), %xmm1
	vmovsd	16(%rsi), %xmm2
	vmovsd	24(%rsi), %xmm3
	mov	%rbx, %rax			# j counter = n
	.p2align 4
.Lr1_gj:
	vmovsd	(%r10), %xmm4			# y_1[j]
	vmulsd	(%r11), %xmm4, %xmm5		# A[i0][j]   * y_1[j]
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	(%rdx), %xmm4, %xmm5		# A[i0+1][j] * y_1[j]
	vaddsd	%xmm5, %xmm1, %xmm1
	vmulsd	(%rcx), %xmm4, %xmm5		# A[i0+2][j] * y_1[j]
	vaddsd	%xmm5, %xmm2, %xmm2
	vmulsd	(%r9),  %xmm4, %xmm5		# A[i0+3][j] * y_1[j]
	vaddsd	%xmm5, %xmm3, %xmm3
	add	$8, %r10
	add	$8, %r11
	add	$8, %rdx
	add	$8, %rcx
	add	$8, %r9
	dec	%rax
	jnz	.Lr1_gj
	vmovsd	%xmm0, (%rsi)
	vmovsd	%xmm1, 8(%rsi)
	vmovsd	%xmm2, 16(%rsi)
	vmovsd	%xmm3, 24(%rsi)
	add	$32, %rsi			# next 4 rows
	dec	%r8
	jnz	.Lr1_group
.Lr1_single_setup:
	mov	%rbx, %r8
	and	$3, %r8				# remaining rows (0..3)
	test	%r8, %r8
	jz	.Lr1_done
.Lr1_single:
	mov	%rsi, %r11
	sub	%rdi, %r11			# i * 8
	imul	%rbx, %r11			# i * n * 8
	add	%rbp, %r11			# p0 = &A[i][0]
	vmovsd	(%rsi), %xmm0			# chain starts at x1[i]
	mov	%r12, %r10
	mov	%rbx, %rax			# j counter = n
	.p2align 4
.Lr1_sj:
	vmovsd	(%r10), %xmm4			# y_1[j]
	vmulsd	(%r11), %xmm4, %xmm5		# A[i*n+j] * y_1[j]
	vaddsd	%xmm5, %xmm0, %xmm0
	add	$8, %r10
	add	$8, %r11
	dec	%rax
	jnz	.Lr1_sj
	vmovsd	%xmm0, (%rsi)
	add	$8, %rsi
	dec	%r8
	jnz	.Lr1_single
.Lr1_done:

/* ---------------------------------------------------------------------
 * Part 2:  x2[i] += sum_j A[j*n + i] * y_2[j]
 * Vectorise over i: process 8 columns (x2 lanes) at a time; for each j
 * the whole contiguous piece A[j*n + i0 .. i0+7] is multiplied by
 * y_2[j] and added lane-wise.  Within a lane the products are added in
 * increasing j order, exactly like the C loop (and the accumulator is
 * initialised from x2[i], so the whole order is identical).
 * The column pointer advances by one A row per j (stride n*8).
 * ------------------------------------------------------------------ */
	mov	%r14, %rdx			# running x2 pointer
	mov	%rbx, %r8
	shr	$3, %r8				# number of full 8-column groups
	test	%r8, %r8
	jz	.Lc1_single_setup
.Lc1_group:
	vmovupd	(%rdx), %ymm0			# acc lanes 0-3  = x2[i0 .. i0+3]
	vmovupd	32(%rdx), %ymm1			# acc lanes 4-7  = x2[i0+4 .. i0+7]
	mov	%rdx, %r9
	sub	%r14, %r9			# i0 * 8 bytes
	add	%rbp, %r9			# &A[0][i0]  (row j = 0)
	mov	%r13, %r10			# running pointer into y_2
	mov	%rbx, %r11			# j counter = n
	.p2align 4
.Lc1_j:
	vbroadcastsd	(%r10), %ymm2		# y_2[j]
	vmovupd	(%r9), %ymm3			# A[j*n + i0 .. i0+3]
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	32(%r9), %ymm4			# A[j*n + i0+4 .. i0+7]
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	add	%r15, %r9			# advance to A row j+1 (same cols)
	add	$8, %r10
	dec	%r11
	jnz	.Lc1_j
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, 32(%rdx)
	add	$64, %rdx			# next 8 columns
	dec	%r8
	jnz	.Lc1_group
.Lc1_single_setup:
	mov	%rbx, %r8
	and	$7, %r8				# remaining columns (0..7)
	test	%r8, %r8
	jz	.Lc1_done
.Lc1_single:
	vmovsd	(%rdx), %xmm0			# chain starts at x2[i]
	mov	%rdx, %r9
	sub	%r14, %r9			# i * 8 bytes
	add	%rbp, %r9			# &A[0][i]
	mov	%r13, %r10
	mov	%rbx, %r11			# j counter = n
	.p2align 4
.Lc1_sj:
	vmovsd	(%r9), %xmm3			# A[j*n + i]
	vmulsd	(%r10), %xmm3, %xmm3		# * y_2[j]
	vaddsd	%xmm3, %xmm0, %xmm0
	add	%r15, %r9			# advance to A row j+1
	add	$8, %r10
	dec	%r11
	jnz	.Lc1_sj
	vmovsd	%xmm0, (%rdx)
	add	$8, %rdx
	dec	%r8
	jnz	.Lc1_single
.Lc1_done:

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
