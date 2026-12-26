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
	subq	$32, %rsp

	/* Stack arguments after six pushes and the 32-byte local frame. */
	movq	88(%rsp), %r10		/* B */
	movq	96(%rsp), %r11		/* C */

	/* Spill alpha and beta so they can be broadcast with AVX. */
	vmovsd	%xmm0, (%rsp)
	vmovsd	%xmm1, 8(%rsp)

	/* Full-vector element counts. */
	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, 16(%rsp)		/* nj & ~3 */
	movq	%rcx, %rax
	andq	$-4, %rax
	movq	%rax, 24(%rsp)		/* nl & ~3 */

	vbroadcastsd	(%rsp), %ymm5	/* alpha in all four lanes */
	vbroadcastsd	8(%rsp), %ymm6	/* beta in all four lanes */

	/*
	 * First product:
	 *   tmp = alpha * (A * B)
	 *
	 * For each row i, form the first rank-1 product directly, then add
	 * the remaining rank-1 products, and finally scale the row by alpha.
	 */
	xorl	%ebx, %ebx		/* i */
	movq	%r9, %r14		/* current row of A */
	movq	%r8, %r15		/* current row of tmp */

.Lab_i_loop:
	cmpq	%rbx, %rdi
	jle	.Lab_finished

	movq	%r10, %r13		/* row 0 of B */
	vbroadcastsd	(%r14), %ymm4
	xorl	%r12d, %r12d		/* j */

.Lab_first_vector:
	cmpq	16(%rsp), %r12
	jae	.Lab_first_scalar
	vmovupd	(%r13,%r12,8), %ymm2
	vmulpd	%ymm2, %ymm4, %ymm2
	vmovupd	%ymm2, (%r15,%r12,8)
	addq	$4, %r12
	jmp	.Lab_first_vector

.Lab_first_scalar:
	cmpq	%rsi, %r12
	jae	.Lab_first_done
	vmovsd	(%r13,%r12,8), %xmm2
	vmulsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%r12,8)
	incq	%r12
	jmp	.Lab_first_scalar

.Lab_first_done:
	leaq	(%r13,%rsi,8), %r13	/* row 1 of B */
	movl	$1, %ebp		/* k */

.Lab_k_loop:
	cmpq	%rbp, %rdx
	jle	.Lab_scale_row
	vbroadcastsd	(%r14,%rbp,8), %ymm4
	xorl	%r12d, %r12d		/* j */

.Lab_vector:
	cmpq	16(%rsp), %r12
	jae	.Lab_scalar
	vmovupd	(%r15,%r12,8), %ymm2
	vmovupd	(%r13,%r12,8), %ymm3
	vmulpd	%ymm3, %ymm4, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%r12,8)
	addq	$4, %r12
	jmp	.Lab_vector

.Lab_scalar:
	cmpq	%rsi, %r12
	jae	.Lab_k_done
	vmovsd	(%r15,%r12,8), %xmm2
	vmovsd	(%r13,%r12,8), %xmm3
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%r12,8)
	incq	%r12
	jmp	.Lab_scalar

.Lab_k_done:
	leaq	(%r13,%rsi,8), %r13	/* next row of B */
	incq	%rbp
	jmp	.Lab_k_loop

.Lab_scale_row:
	/* Scale this tmp row by alpha. */
	xorl	%r12d, %r12d

.Lab_scale_vector:
	cmpq	16(%rsp), %r12
	jae	.Lab_scale_scalar
	vmovupd	(%r15,%r12,8), %ymm2
	vmulpd	%ymm5, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%r12,8)
	addq	$4, %r12
	jmp	.Lab_scale_vector

.Lab_scale_scalar:
	cmpq	%rsi, %r12
	jae	.Lab_row_done
	vmovsd	(%r15,%r12,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%r12,8)
	incq	%r12
	jmp	.Lab_scale_scalar

.Lab_row_done:
	leaq	(%r14,%rdx,8), %r14	/* next row of A */
	leaq	(%r15,%rsi,8), %r15	/* next row of tmp */
	incq	%rbx
	jmp	.Lab_i_loop

.Lab_finished:
	/*
	 * Second product:
	 *   D = tmp * C + beta * D
	 *
	 * Row i starts as beta*D + tmp[i,0]*C[0,:], followed by the
	 * remaining rank-1 additions.
	 */
	movq	96(%rsp), %r11		/* C */
	movq	104(%rsp), %r10		/* D */

	xorl	%ebx, %ebx		/* i */
	movq	%r8, %r14		/* current row of tmp */
	movq	%r10, %r15		/* current row of D */

.Ld_i_loop:
	cmpq	%rbx, %rdi
	jle	.Lall_done

	movq	%r11, %r13		/* row 0 of C */
	vbroadcastsd	(%r14), %ymm4
	xorl	%r12d, %r12d		/* j */

.Ld_first_vector:
	cmpq	24(%rsp), %r12
	jae	.Ld_first_scalar
	vmovupd	(%r13,%r12,8), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2	/* tmp * C */
	vmovupd	(%r15,%r12,8), %ymm3
	vmulpd	%ymm6, %ymm3, %ymm3	/* beta * D */
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15,%r12,8)
	addq	$4, %r12
	jmp	.Ld_first_vector

.Ld_first_scalar:
	cmpq	%rcx, %r12
	jae	.Ld_first_done
	vmovsd	(%r15,%r12,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	/* beta * D */
	vmovsd	(%r13,%r12,8), %xmm3
	vmulsd	%xmm4, %xmm3, %xmm3	/* tmp * C */
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%r12,8)
	incq	%r12
	jmp	.Ld_first_scalar

.Ld_first_done:
	leaq	(%r13,%rcx,8), %r13	/* row 1 of C */
	movl	$1, %ebp		/* k */

.Ld_k_loop:
	cmpq	%rbp, %rsi
	jle	.Ld_row_done
	vbroadcastsd	(%r14,%rbp,8), %ymm4
	xorl	%r12d, %r12d		/* j */

.Ld_vector:
	cmpq	24(%rsp), %r12
	jae	.Ld_scalar
	vmovupd	(%r15,%r12,8), %ymm2
	vmovupd	(%r13,%r12,8), %ymm3
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%r12,8)
	addq	$4, %r12
	jmp	.Ld_vector

.Ld_scalar:
	cmpq	%rcx, %r12
	jae	.Ld_k_done
	vmovsd	(%r15,%r12,8), %xmm2
	vmovsd	(%r13,%r12,8), %xmm3
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%r12,8)
	incq	%r12
	jmp	.Ld_scalar

.Ld_k_done:
	leaq	(%r13,%rcx,8), %r13	/* next row of C */
	incq	%rbp
	jmp	.Ld_k_loop

.Ld_row_done:
	leaq	(%r14,%rsi,8), %r14	/* next row of tmp */
	leaq	(%r15,%rcx,8), %r15	/* next row of D */
	incq	%rbx
	jmp	.Ld_i_loop

.Lall_done:
	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
