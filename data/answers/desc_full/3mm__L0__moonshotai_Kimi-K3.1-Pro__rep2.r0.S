	.text
	.p2align 4
	.globl	mm3
	.type	mm3, @function

/*
 * Compute one row-major matrix product.
 *
 * Register convention on entry to the macro:
 *   rdi    = current row of the left input matrix
 *   rsi    = current row of the output matrix
 *   r9     = base address of the right input matrix
 *   r10    = number of output rows remaining
 *   r11    = right-matrix row stride, and output row stride, in bytes
 *   \inner = inner dimension
 *   \cols  = number of output columns
 *
 * The other arguments are not modified. Sixteen columns are accumulated
 * in registers at a time, followed by four-column and scalar tails.
 */
	.macro	MATMUL inner, cols
.Lmm_row\@:
	xorl	%eax, %eax			/* output column */

.Lmm_vec16_test\@:
	movq	\cols, %rdx
	subq	%rax, %rdx
	cmpq	$16, %rdx
	jl	.Lmm_vec4_test\@

	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	leaq	(%r9,%rax,8), %rdx		/* right[0][column] */
	movq	%rdi, %rcx			/* left row */
	movq	\inner, %r8

.Lmm_k16\@:
	vbroadcastsd	(%rcx), %ymm4

	vmulpd	0(%rdx), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rdx), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	64(%rdx), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	96(%rdx), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$8, %rcx
	addq	%r11, %rdx
	decq	%r8
	jnz	.Lmm_k16\@

	vmovupd	%ymm0, 0(%rsi,%rax,8)
	vmovupd	%ymm1, 32(%rsi,%rax,8)
	vmovupd	%ymm2, 64(%rsi,%rax,8)
	vmovupd	%ymm3, 96(%rsi,%rax,8)

	addq	$16, %rax
	jmp	.Lmm_vec16_test\@

.Lmm_vec4_test\@:
	movq	\cols, %rdx
	subq	%rax, %rdx
	cmpq	$4, %rdx
	jl	.Lmm_scalar_test\@

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r9,%rax,8), %rdx
	movq	%rdi, %rcx
	movq	\inner, %r8

.Lmm_k4\@:
	vbroadcastsd	(%rcx), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	$8, %rcx
	addq	%r11, %rdx
	decq	%r8
	jnz	.Lmm_k4\@

	vmovupd	%ymm0, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.Lmm_vec4_test\@

.Lmm_scalar_test\@:
	cmpq	\cols, %rax
	jge	.Lmm_row_done\@

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r9,%rax,8), %rdx
	movq	%rdi, %rcx
	movq	\inner, %r8

.Lmm_k1\@:
	vmovsd	(%rcx), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$8, %rcx
	addq	%r11, %rdx
	decq	%r8
	jnz	.Lmm_k1\@

	vmovsd	%xmm0, (%rsi,%rax,8)
	incq	%rax
	jmp	.Lmm_scalar_test\@

.Lmm_row_done\@:
	leaq	(%rdi,\inner,8), %rdi		/* next left-input row */
	addq	%r11, %rsi			/* next output row */
	decq	%r10
	jnz	.Lmm_row\@
	.endm

mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save the dimensions and E in callee-saved registers. */
	movq	%rdi, %r12			/* ni */
	movq	%rsi, %r13			/* nj */
	movq	%rdx, %r14			/* nk */
	movq	%rcx, %r15			/* nl */
	movq	%r8, %rbx			/* nm */
	movq	%r9, %rbp			/* E */

	/*
	 * Stack arguments after the six pushes:
	 *   56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F
	 *   80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
	 */

	/* E = A * B */
	movq	56(%rsp), %rdi
	movq	%rbp, %rsi
	movq	64(%rsp), %r9
	movq	%r12, %r10
	leaq	0(,%r13,8), %r11
	MATMUL	%r14, %r13

	/* F = C * D */
	movq	80(%rsp), %rdi
	movq	72(%rsp), %rsi
	movq	88(%rsp), %r9
	movq	%r13, %r10
	leaq	0(,%r15,8), %r11
	MATMUL	%rbx, %r15

	/* G = E * F */
	movq	%rbp, %rdi
	movq	96(%rsp), %rsi
	movq	72(%rsp), %r9
	movq	%r12, %r10
	leaq	0(,%r15,8), %r11
	MATMUL	%r13, %r15

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
