	.text

	/*
	 * Register-blocked matrix multiplication macro.
	 *
	 * Input registers:
	 *   r12 = number of output rows (M), at least 1
	 *   r13 = number of output columns (N), at least 1
	 *   r14 = inner dimension (K), at least 1
	 *   rbx = left input matrix, M x K
	 *   rbp = right input matrix, K x N
	 *   rdi = output matrix, M x N
	 *
	 * Four vectors (16 columns) are accumulated in registers at a time.
	 * Vector and scalar tails handle every possible column count.
	 */
	.macro MATMUL
	movq	%r13, %r15
	shlq	$3, %r15		/* right-hand matrix row stride */

.Lmm3_row\@:
	movq	%r13, %rsi		/* columns remaining in this row */
	movq	%rbp, %rdx		/* right-hand matrix, current column */

.Lmm3_column\@:
	cmpq	$16, %rsi
	jl	.Lmm3_check_four\@

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%rbx, %rcx		/* left matrix scan pointer */
	movq	%rdx, %r8		/* right matrix scan pointer */
	movq	%r14, %r9		/* K iterations */

.Lmm3_k16\@:
	vbroadcastsd	(%rcx), %ymm4

	vmulpd	0(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	64(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	96(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$8, %rcx
	addq	%r15, %r8
	decq	%r9
	jnz	.Lmm3_k16\@

	vmovupd	%ymm0, 0(%rdi)
	vmovupd	%ymm1, 32(%rdi)
	vmovupd	%ymm2, 64(%rdi)
	vmovupd	%ymm3, 96(%rdi)

	addq	$128, %rdi
	addq	$128, %rdx
	subq	$16, %rsi
	jmp	.Lmm3_column\@

.Lmm3_check_four\@:
	cmpq	$4, %rsi
	jl	.Lmm3_scalar_tail\@

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rbx, %rcx
	movq	%rdx, %r8
	movq	%r14, %r9

.Lmm3_k4\@:
	vbroadcastsd	(%rcx), %ymm4
	vmulpd	(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	$8, %rcx
	addq	%r15, %r8
	decq	%r9
	jnz	.Lmm3_k4\@

	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %rdx
	subq	$4, %rsi
	jmp	.Lmm3_column\@

.Lmm3_scalar_tail\@:
	testq	%rsi, %rsi
	jz	.Lmm3_row_done\@

.Lmm3_scalar_column\@:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rbx, %rcx
	movq	%rdx, %r8
	movq	%r14, %r9

.Lmm3_k1\@:
	vmovsd	(%rcx), %xmm1
	vmulsd	(%r8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rcx
	addq	%r15, %r8
	decq	%r9
	jnz	.Lmm3_k1\@

	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %rdx
	decq	%rsi
	jnz	.Lmm3_scalar_column\@

.Lmm3_row_done\@:
	/* Every dot-product loop leaves rcx immediately past the input row. */
	movq	%rcx, %rbx
	decq	%r12
	jnz	.Lmm3_row\@
	.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$96, %rsp

	/*
	 * Local stack slots:
	 *   0: ni       8: nj      16: nk      24: nl
	 *  32: nm      40: E       48: A       56: B
	 *  64: F       72: C       80: D       88: G
	 *
	 * After the saves and allocation, the incoming stack arguments are
	 * at offsets 152, 160, 168, 176, 184, and 192 respectively.
	 */
	movq	%rdi, 0(%rsp)
	movq	%rsi, 8(%rsp)
	movq	%rdx, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%r8, 32(%rsp)
	movq	%r9, 40(%rsp)

	movq	152(%rsp), %rax
	movq	%rax, 48(%rsp)		/* A */
	movq	160(%rsp), %rax
	movq	%rax, 56(%rsp)		/* B */
	movq	168(%rsp), %rax
	movq	%rax, 64(%rsp)		/* F */
	movq	176(%rsp), %rax
	movq	%rax, 72(%rsp)		/* C */
	movq	184(%rsp), %rax
	movq	%rax, 80(%rsp)		/* D */
	movq	192(%rsp), %rax
	movq	%rax, 88(%rsp)		/* G */

	/* E(ni,nj) = A(ni,nk) * B(nk,nj). */
	movq	0(%rsp), %r12
	movq	8(%rsp), %r13
	movq	16(%rsp), %r14
	movq	48(%rsp), %rbx
	movq	56(%rsp), %rbp
	movq	40(%rsp), %rdi
	MATMUL

	/* F(nj,nl) = C(nj,nm) * D(nm,nl). */
	movq	8(%rsp), %r12
	movq	24(%rsp), %r13
	movq	32(%rsp), %r14
	movq	72(%rsp), %rbx
	movq	80(%rsp), %rbp
	movq	64(%rsp), %rdi
	MATMUL

	/* G(ni,nl) = E(ni,nj) * F(nj,nl). */
	movq	0(%rsp), %r12
	movq	24(%rsp), %r13
	movq	8(%rsp), %r14
	movq	40(%rsp), %rbx
	movq	64(%rsp), %rbp
	movq	88(%rsp), %rdi
	MATMUL

	vzeroupper
	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
