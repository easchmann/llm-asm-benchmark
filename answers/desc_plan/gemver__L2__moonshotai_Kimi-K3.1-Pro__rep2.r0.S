	.text
	.globl	gemver
	.type	gemver, @function

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	/* Save the scalar arguments before reusing the XMM registers. */
	movsd	%xmm0, -48(%rbp)	/* alpha */
	movsd	%xmm1, -56(%rbp)	/* beta  */

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* original A base */
	movq	24(%rbp), %r14		/* x */
	movq	16(%rbp), %r15		/* w */

	movq	%r12, %rbx
	shlq	$3, %rbx		/* row stride = 8*n bytes */

	movq	%r12, %r10
	andq	$-4, %r10		/* nv = n rounded down to a multiple of 4 */

	/*
	 * Stage 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j].
	 * RDI is the current row pointer and RAX is i.
	 */
	movq	%r13, %rdi
	xorl	%eax, %eax

.Lgemver_update_A_row:
	vbroadcastsd	(%rdx,%rax,8), %ymm4	/* u1[i] */
	vbroadcastsd	(%r8,%rax,8), %ymm5	/* u2[i] */
	xorl	%r11d, %r11d			/* j = 0 */

.Lgemver_update_A_vector:
	cmpq	%r10, %r11
	jae	.Lgemver_update_A_tail

	vmovupd	(%rdi,%r11,8), %ymm0
	vmovupd	(%rcx,%r11,8), %ymm1
	vmulpd	%ymm1, %ymm4, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	(%r9,%r11,8), %ymm1
	vmulpd	%ymm1, %ymm5, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	vmovupd	%ymm0, (%rdi,%r11,8)
	addq	$4, %r11
	jmp	.Lgemver_update_A_vector

.Lgemver_update_A_tail:
	cmpq	%r12, %r11
	jae	.Lgemver_update_A_row_done

	vmovsd	(%rdi,%r11,8), %xmm0
	vmulsd	(%rcx,%r11,8), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	(%r9,%r11,8), %xmm5, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%r11,8)

	incq	%r11
	jmp	.Lgemver_update_A_tail

.Lgemver_update_A_row_done:
	addq	%rbx, %rdi
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lgemver_update_A_row

	/*
	 * Stage 2: x[j] += beta*y[i]*A[i,j], accumulating rows in
	 * increasing i order.  RSI is a running pointer to y[i].
	 */
	movq	%r13, %rdi
	movq	32(%rbp), %rsi		/* y */
	xorl	%eax, %eax
	vbroadcastsd	-56(%rbp), %ymm6	/* beta in every lane */

.Lgemver_update_x_row:
	vbroadcastsd	(%rsi), %ymm4
	vmulpd	%ymm6, %ymm4, %ymm4	/* beta*y[i] in every lane */
	xorl	%r11d, %r11d

.Lgemver_update_x_vector:
	cmpq	%r10, %r11
	jae	.Lgemver_update_x_tail

	vmovupd	(%rdi,%r11,8), %ymm0
	vmovupd	(%r14,%r11,8), %ymm1
	vmulpd	%ymm0, %ymm4, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r14,%r11,8)

	addq	$4, %r11
	jmp	.Lgemver_update_x_vector

.Lgemver_update_x_tail:
	cmpq	%r12, %r11
	jae	.Lgemver_update_x_row_done

	vmovsd	(%rdi,%r11,8), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vaddsd	(%r14,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r11,8)

	incq	%r11
	jmp	.Lgemver_update_x_tail

.Lgemver_update_x_row_done:
	addq	%rbx, %rdi
	addq	$8, %rsi
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lgemver_update_x_row

	/* Complete stage 2 by adding z to x. */
	movq	40(%rbp), %rdx		/* z */
	xorl	%r11d, %r11d

.Lgemver_add_z_vector:
	cmpq	%r10, %r11
	jae	.Lgemver_add_z_tail

	vmovupd	(%r14,%r11,8), %ymm0
	vmovupd	(%rdx,%r11,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%r11,8)

	addq	$4, %r11
	jmp	.Lgemver_add_z_vector

.Lgemver_add_z_tail:
	cmpq	%r12, %r11
	jae	.Lgemver_add_z_done

	vmovsd	(%r14,%r11,8), %xmm0
	vaddsd	(%rdx,%r11,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r11,8)

	incq	%r11
	jmp	.Lgemver_add_z_tail

.Lgemver_add_z_done:
	/*
	 * Stage 3: w[i] += alpha * dot(A[i,:], x).
	 * RSI is a running pointer to w[i].
	 */
	movq	%r13, %rdi
	movq	%r15, %rsi
	xorl	%eax, %eax

.Lgemver_update_w_row:
	vxorpd	%ymm4, %ymm4, %ymm4	/* four-lane dot-product accumulator */
	xorl	%r11d, %r11d

.Lgemver_dot_vector:
	cmpq	%r10, %r11
	jae	.Lgemver_dot_reduce

	vmovupd	(%rdi,%r11,8), %ymm0
	vmovupd	(%r14,%r11,8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	addq	$4, %r11
	jmp	.Lgemver_dot_vector

.Lgemver_dot_reduce:
	vextractf128	$1, %ymm4, %xmm1
	vaddpd	%xmm1, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4

.Lgemver_dot_tail:
	cmpq	%r12, %r11
	jae	.Lgemver_dot_done

	vmovsd	(%rdi,%r11,8), %xmm0
	vmulsd	(%r14,%r11,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4

	incq	%r11
	jmp	.Lgemver_dot_tail

.Lgemver_dot_done:
	vmulsd	-48(%rbp), %xmm4, %xmm0	/* alpha * dot product */
	vaddsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)

	addq	%rbx, %rdi
	addq	$8, %rsi
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lgemver_update_w_row

	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	vzeroupper
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
