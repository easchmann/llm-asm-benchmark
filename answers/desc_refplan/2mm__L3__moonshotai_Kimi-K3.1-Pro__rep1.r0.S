	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Stack arguments after the six pushes. */
	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %r12		/* D */

	/*
	 * Phase 1: tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j].
	 */
	movq	%r9, %r14		/* current row of A */
	movq	%r8, %r13		/* current row of tmp */
	movq	%rsi, %r9
	andq	$-4, %r9		/* nj rounded down to a multiple of 4 */
	xorl	%ebx, %ebx		/* i = 0 */

.Lphase1_i:
	/* Clear the current tmp row. */
	xorl	%eax, %eax		/* j = 0 */
	vxorpd	%ymm4, %ymm4, %ymm4
.Lphase1_zero_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_zero_scalar
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_zero_vector

.Lphase1_zero_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_k_init
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_zero_scalar

.Lphase1_k_init:
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r10, %r15		/* current row of B */
	testq	%rdx, %rdx
	jle	.Lphase1_next_i

.Lphase1_k:
	/* Broadcast alpha * A[i][k]. */
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2

	xorl	%eax, %eax		/* j = 0 */
.Lphase1_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_scalar
	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_vector

.Lphase1_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_next_k
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r13,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_scalar

.Lphase1_next_k:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15	/* next row of B */
	cmpq	%rdx, %rbp
	jl	.Lphase1_k

.Lphase1_next_i:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	leaq	(%r14,%rdx,8), %r14	/* next row of A */
	cmpq	%rdi, %rbx
	jl	.Lphase1_i

	/*
	 * Phase 2: D[i][l] = beta * D[i][l]
	 *                    + sum_j tmp[i][j] * C[j][l].
	 */
	xorl	%ebx, %ebx		/* i = 0 */
	movq	%r8, %r13		/* current row of tmp */
	movq	%r12, %r14		/* current row of D */
	movq	%rcx, %r9
	andq	$-4, %r9		/* nl rounded down to a multiple of 4 */
	vbroadcastsd %xmm1, %ymm3	/* beta */

.Lphase2_i:
	/* Scale the current D row by beta. */
	xorl	%eax, %eax		/* l = 0 */
.Lphase2_scale_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_scale_scalar
	vmovupd	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_scale_vector

.Lphase2_scale_scalar:
	cmpq	%rcx, %rax
	jge	.Lphase2_j_init
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_scale_scalar

.Lphase2_j_init:
	xorl	%ebp, %ebp		/* j = 0 */
	movq	%r11, %r15		/* current row of C */
	testq	%rsi, %rsi
	jle	.Lphase2_next_i

.Lphase2_j:
	vbroadcastsd (%r13,%rbp,8), %ymm2
	xorl	%eax, %eax		/* l = 0 */

.Lphase2_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_scalar
	vmovupd	(%r14,%rax,8), %ymm4
	vmovupd	(%r15,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_vector

.Lphase2_scalar:
	cmpq	%rcx, %rax
	jge	.Lphase2_next_j
	vmovsd	(%r15,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	(%r14,%rax,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_scalar

.Lphase2_next_j:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15	/* next row of C */
	cmpq	%rsi, %rbp
	jl	.Lphase2_j

.Lphase2_next_i:
	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	/* next row of tmp */
	leaq	(%r14,%rcx,8), %r14	/* next row of D */
	cmpq	%rdi, %rbx
	jl	.Lphase2_i

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	vzeroupper
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
