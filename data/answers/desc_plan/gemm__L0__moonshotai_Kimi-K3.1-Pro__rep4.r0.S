	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Save arguments in persistent registers. */
	movq	%rdi, %rbp		/* rows remaining = ni */
	movq	%rsi, %r15		/* nj */
	movq	%rdx, %rbx		/* nk */
	movq	%rcx, %r12		/* current C row */
	movq	%r8,  %r13		/* current A row */
	movq	%r9,  %r14		/* B base pointer */

	/* Byte strides and the vectorized portion of each row. */
	movq	%rsi, %rdi
	salq	$3, %rdi		/* C/B row stride = nj * 8 */
	movq	%rdx, %rsi
	salq	$3, %rsi		/* A row stride = nk * 8 */
	movq	%r15, %rdx
	andq	$-4, %rdx		/* nv = nj rounded down to a multiple of 4 */

	/* Replicate alpha and beta in all four vector lanes. */
	vbroadcastsd	%xmm0, %ymm0
	vbroadcastsd	%xmm1, %ymm1

.Lgemm_row_loop:
	/* Scale the entire current C row by beta. */
	xorl	%eax, %eax		/* j = 0 */

.Lgemm_scale_vector_loop:
	cmpq	%rdx, %rax
	jae	.Lgemm_scale_scalar_loop
	vmovupd	(%r12,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lgemm_scale_vector_loop

.Lgemm_scale_scalar_loop:
	cmpq	%r15, %rax
	jae	.Lgemm_scale_done
	vmovsd	(%r12,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r12,%rax,8)
	incq	%rax
	jmp	.Lgemm_scale_scalar_loop

.Lgemm_scale_done:
	/* Accumulate over k for this row. */
	xorl	%r10d, %r10d		/* k = 0 */
	movq	%r14, %r11		/* current B row = B */

.Lgemm_k_loop:
	cmpq	%rbx, %r10
	jae	.Lgemm_row_done

	/* YMM2 = alpha * A[i,k], replicated in all four lanes. */
	vbroadcastsd	(%r13,%r10,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2

	xorl	%eax, %eax		/* j = 0 */

.Lgemm_accum_vector_loop:
	cmpq	%rdx, %rax
	jae	.Lgemm_accum_scalar_loop
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r12,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r12,%rax,8)
	addq	$4, %rax
	jmp	.Lgemm_accum_vector_loop

.Lgemm_accum_scalar_loop:
	cmpq	%r15, %rax
	jae	.Lgemm_k_done
	vmulsd	(%r11,%rax,8), %xmm2, %xmm3
	vmovsd	(%r12,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r12,%rax,8)
	incq	%rax
	jmp	.Lgemm_accum_scalar_loop

.Lgemm_k_done:
	incq	%r10
	addq	%rdi, %r11		/* advance B by one row */
	jmp	.Lgemm_k_loop

.Lgemm_row_done:
	addq	%rdi, %r12		/* next C row */
	addq	%rsi, %r13		/* next A row */
	decq	%rbp
	jne	.Lgemm_row_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
