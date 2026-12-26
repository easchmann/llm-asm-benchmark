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

	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %r12		/* D */

	/* Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]. */
	movq	%r8, %r13		/* current tmp row */
	movq	%r9, %r14		/* current A row */
	movq	%rsi, %r9
	andq	$-4, %r9		/* nj rounded down to a multiple of 4 */
	xorl	%ebx, %ebx		/* i = 0 */

.Lphase1_row:
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax		/* j = 0 */

.Lphase1_zero_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_zero_scalar
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_zero_vector

.Lphase1_zero_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_zero_done
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_zero_scalar

.Lphase1_zero_done:
	xorl	%ebp, %ebp		/* k = 0 */
	movq	%r10, %r15		/* current B row */

.Lphase1_k:
	vmulsd	(%r14,%rbp,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2	/* alpha * A[i][k] */
	xorl	%eax, %eax		/* j = 0 */

.Lphase1_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_scalar
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r13,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_vector

.Lphase1_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_next_k
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r13,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_scalar

.Lphase1_next_k:
	incq	%rbp
	leaq	(%r15,%rsi,8), %r15
	cmpq	%rdx, %rbp
	jl	.Lphase1_k

	leaq	(%r13,%rsi,8), %r13	/* next tmp row */
	leaq	(%r14,%rdx,8), %r14	/* next A row */
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lphase1_row

	/* Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]. */
	movq	%rcx, %r9
	andq	$-4, %r9		/* nl rounded down to a multiple of 4 */
	movq	%r8, %r13		/* restart at tmp row 0 */
	movq	%r12, %r14		/* current D row */
	vbroadcastsd	%xmm1, %ymm3
	xorl	%ebx, %ebx		/* i = 0 */

.Lphase2_row:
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
	jge	.Lphase2_scale_done
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_scale_scalar

.Lphase2_scale_done:
	xorl	%ebp, %ebp		/* j = 0 */
	movq	%r11, %r15		/* current C row */

.Lphase2_j:
	vmovsd	(%r13,%rbp,8), %xmm2
	vbroadcastsd	%xmm2, %ymm2	/* tmp[i][j] */
	xorl	%eax, %eax		/* l = 0 */

.Lphase2_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_scalar
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_vector

.Lphase2_scalar:
	cmpq	%rcx, %rax
	jge	.Lphase2_next_j
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_scalar

.Lphase2_next_j:
	incq	%rbp
	leaq	(%r15,%rcx,8), %r15
	cmpq	%rsi, %rbp
	jl	.Lphase2_j

	leaq	(%r13,%rsi,8), %r13	/* next tmp row */
	leaq	(%r14,%rcx,8), %r14	/* next D row */
	incq	%rbx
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

	.section	.note.GNU-stack,"",@progbits
