	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	56(%rsp), %r10		/* B */
	movq	64(%rsp), %r11		/* C */
	movq	72(%rsp), %r12		/* D */

	vbroadcastsd	%xmm1, %ymm3	/* beta in all four lanes */

	/* Phase 1: tmp = alpha * A * B. */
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
	vmovups	%ymm4, (%r13,%rax,8)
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
	movq	%r10, %r15		/* B row 0 */

.Lphase1_k_loop:
	cmpq	%rdx, %rbp
	jge	.Lphase1_next_row

	/* ymm2 = broadcast(alpha * A[i][k]). */
	vmulsd	(%r14,%rbp,8), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax		/* j = 0 */

.Lphase1_j_vector:
	cmpq	%r9, %rax
	jge	.Lphase1_j_scalar
	vmovups	(%r13,%rax,8), %ymm4
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovups	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_j_vector

.Lphase1_j_scalar:
	cmpq	%rsi, %rax
	jge	.Lphase1_next_k
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%r15,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lphase1_j_scalar

.Lphase1_next_k:
	leaq	(%r15,%rsi,8), %r15	/* next B row */
	incq	%rbp
	jmp	.Lphase1_k_loop

.Lphase1_next_row:
	leaq	(%r13,%rsi,8), %r13	/* next tmp row */
	leaq	(%r14,%rdx,8), %r14	/* next A row */
	incq	%rbx
	cmpq	%rdi, %rbx
	jl	.Lphase1_row

	/* Phase 2: D = beta * D + tmp * C. */
	movq	%r8, %r13		/* tmp row 0 */
	movq	%r12, %r14		/* D row 0 */
	movq	%rcx, %r9
	andq	$-4, %r9		/* nl rounded down to a multiple of 4 */
	xorl	%ebx, %ebx		/* i = 0 */

.Lphase2_row:
	xorl	%eax, %eax		/* l = 0 */

.Lphase2_scale_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_scale_scalar
	vmovups	(%r14,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovups	%ymm4, (%r14,%rax,8)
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

.Lphase2_j_loop:
	cmpq	%rsi, %rbp
	jge	.Lphase2_next_row

	vbroadcastsd	(%r13,%rbp,8), %ymm2
	xorl	%eax, %eax		/* l = 0 */

.Lphase2_l_vector:
	cmpq	%r9, %rax
	jge	.Lphase2_l_scalar
	vmovups	(%r14,%rax,8), %ymm4
	vmulpd	(%r15,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovups	%ymm4, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lphase2_l_vector

.Lphase2_l_scalar:
	cmpq	%rcx, %rax
	jge	.Lphase2_next_j
	vmovsd	(%r14,%rax,8), %xmm4
	vmulsd	(%r15,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	incq	%rax
	jmp	.Lphase2_l_scalar

.Lphase2_next_j:
	leaq	(%r15,%rcx,8), %r15	/* next C row */
	incq	%rbp
	jmp	.Lphase2_j_loop

.Lphase2_next_row:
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
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
