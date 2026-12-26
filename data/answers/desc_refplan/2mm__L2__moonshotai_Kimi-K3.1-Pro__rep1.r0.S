	.text
	.p2align 4,,15
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %r12		/* D */

	/* ymm3 = beta broadcast to four lanes; xmm1 remains unchanged. */
	vmovddup	%xmm1, %xmm3
	vinsertf128	$1, %xmm3, %ymm3, %ymm3

	/*
	 * Phase 1: tmp = alpha * A * B.
	 * r13 = current tmp row, r14 = current A row.
	 */
	movq	%r9, %r14
	movq	%r8, %r13
	movq	%rsi, %r9
	andq	$-4, %r9		/* vector part of nj */
	xorl	%ebx, %ebx		/* i = 0 */

.Lphase1_row:
	/* Clear tmp[i][0:nj]. */
	xorl	%eax, %eax
	vxorpd	%ymm2, %ymm2, %ymm2

.Lphase1_zero_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_zero_scalar
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_zero_vector

.Lphase1_zero_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_k_init
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_zero_scalar

.Lphase1_k_init:
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r10, %r15		/* B row 0 */

.Lphase1_k:
	/* ymm2/xmm2 = broadcast(alpha * A[i][k]). */
	vmovsd	(%r14,%rbp,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovddup	%xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2

	xorl	%eax, %eax		/* j = 0 */

.Lphase1_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_scalar
	vmovupd	(%r15,%rax,8), %ymm4
	vmovupd	(%r13,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_vector

.Lphase1_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_k_done
	vmovsd	(%r15,%rax,8), %xmm4
	vmovsd	(%r13,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_scalar

.Lphase1_k_done:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15	/* next B row */
	cmpq	%rdx, %rbp
	jl	.Lphase1_k

	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	/* next tmp row */
	leaq	(%r14,%rdx,8), %r14	/* next A row */
	cmpq	%rdi, %rbx
	jl	.Lphase1_row

	/*
	 * Phase 2: D = beta * D + tmp * C.
	 * r13 = current tmp row, r14 = current D row.
	 */
	movq	%r8, %r13
	movq	%r12, %r14
	movq	%rcx, %r9
	andq	$-4, %r9		/* vector part of nl */
	xorl	%ebx, %ebx		/* i = 0 */

.Lphase2_row:
	/* Scale D[i][0:nl] by beta. */
	xorl	%eax, %eax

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
	movq	%r11, %r15		/* C row 0 */

.Lphase2_j:
	/* ymm2/xmm2 = broadcast(tmp[i][j]). */
	vmovsd	(%r13,%rbp,8), %xmm2
	vmovddup	%xmm2, %xmm2
	vinsertf128	$1, %xmm2, %ymm2, %ymm2

	xorl	%eax, %eax		/* l = 0 */

.Lphase2_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_scalar
	vmovupd	(%r15,%rax,8), %ymm4
	vmovupd	(%r14,%rax,8), %ymm5
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_vector

.Lphase2_scalar:
	cmpq	%rcx, %rax
	jge	.Lphase2_j_done
	vmovsd	(%r15,%rax,8), %xmm4
	vmovsd	(%r14,%rax,8), %xmm5
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_scalar

.Lphase2_j_done:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15	/* next C row */
	cmpq	%rsi, %rbp
	jl	.Lphase2_j

	incq	%rbx
	leaq	(%r13,%rsi,8), %r13	/* next tmp row */
	leaq	(%r14,%rcx,8), %r14	/* next D row */
	cmpq	%rdi, %rbx
	jl	.Lphase2_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
