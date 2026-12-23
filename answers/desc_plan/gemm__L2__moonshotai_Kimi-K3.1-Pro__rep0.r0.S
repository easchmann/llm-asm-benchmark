	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	/* Spill alpha and beta for memory-form broadcasts. */
	vmovsd	%xmm0, 0(%rsp)
	vmovsd	%xmm1, 8(%rsp)

	/* Preserve the arguments in persistent registers. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* C */
	movq	%r8, %rbx		/* A */
	movq	%r9, %rbp		/* B */

	vbroadcastsd	0(%rsp), %ymm0	/* alpha in every lane */
	vbroadcastsd	8(%rsp), %ymm1	/* beta in every lane */

	movq	%r13, %r10
	andq	$-4, %r10		/* njv = nj & ~3 */
	movq	%r13, %r11
	shlq	$3, %r11		/* rowBytes = 8 * nj */

	movq	%r15, %rax		/* current C row */
	movq	%rbx, %rsi		/* current A row */
	xorl	%edi, %edi		/* i = 0 */

.L_i_loop:
	cmpq	%r12, %rdi
	jge	.L_done

	/* Scale C(i,:) by beta. */
	xorl	%r9d, %r9d		/* j = 0 */
.L_scale_vector:
	cmpq	%r10, %r9
	jge	.L_scale_scalar
	vmovupd	(%rax,%r9,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax,%r9,8)
	addq	$4, %r9
	jmp	.L_scale_vector

.L_scale_scalar:
	cmpq	%r13, %r9
	jge	.L_scale_done
	vmovsd	(%rax,%r9,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax,%r9,8)
	incq	%r9
	jmp	.L_scale_scalar

.L_scale_done:
	xorl	%edx, %edx		/* k = 0 */
	movq	%rsi, %rcx		/* pointer to A(i,k) */
	movq	%rbp, %r8		/* pointer to B(k,0) */

.L_k_loop:
	cmpq	%r14, %rdx
	jge	.L_row_done

	/* Broadcast alpha * A(i,k). */
	vbroadcastsd	(%rcx), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2

	xorl	%r9d, %r9d		/* j = 0 */
.L_update_vector:
	cmpq	%r10, %r9
	jge	.L_update_scalar
	vmovupd	(%r8,%r9,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%rax,%r9,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rax,%r9,8)
	addq	$4, %r9
	jmp	.L_update_vector

.L_update_scalar:
	cmpq	%r13, %r9
	jge	.L_k_done
	vmovsd	(%r8,%r9,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rax,%r9,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax,%r9,8)
	incq	%r9
	jmp	.L_update_scalar

.L_k_done:
	addq	$8, %rcx		/* next A(i,k) */
	addq	%r11, %r8		/* next B row */
	incq	%rdx
	jmp	.L_k_loop

.L_row_done:
	movq	%rcx, %rsi		/* next A row */
	addq	%r11, %rax		/* next C row */
	incq	%rdi
	jmp	.L_i_loop

.L_done:
	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
