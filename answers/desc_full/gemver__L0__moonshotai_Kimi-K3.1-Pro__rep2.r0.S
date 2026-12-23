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

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	16(%rbp), %r15		/* w */
	movq	24(%rbp), %r14		/* x */
	movq	32(%rbp), %rbx		/* y */

	movq	%r12, %rdi
	andq	$-4, %rdi		/* largest multiple of 4 <= n */

	/*
	 * A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
	 *
	 * rdx = u1, rcx = v1, r8 = u2, r9 = v2.
	 * r10 = i, r11 = pointer to row A[i].
	 */
	xorl	%r10d, %r10d
	movq	%r13, %r11
.Lupdate_a_row:
	vbroadcastsd	(%rdx,%r10,8), %ymm2
	vbroadcastsd	(%r8,%r10,8), %ymm3
	xorl	%eax, %eax		/* j */

	testq	%rdi, %rdi
	je	.Lupdate_a_scalar_test
.Lupdate_a_vector:
	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%r9,%rax,8), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vmovupd	(%r11,%rax,8), %ymm6
	vaddpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rdi, %rax
	jb	.Lupdate_a_vector

.Lupdate_a_scalar_test:
	cmpq	%r12, %rax
	jae	.Lupdate_a_next_row
.Lupdate_a_scalar:
	vmovsd	(%rcx,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vmovsd	(%r11,%rax,8), %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r11,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lupdate_a_scalar

.Lupdate_a_next_row:
	incq	%r10
	leaq	(%r11,%r12,8), %r11
	cmpq	%r12, %r10
	jb	.Lupdate_a_row

	/*
	 * x[i] += beta * A[j,i] * y[j].
	 *
	 * Iterate over j on the outside so A is accessed contiguously.
	 * Every individual x[i] still receives its contributions in
	 * increasing j order.  r10 = j, r11 = pointer to row A[j].
	 */
	vbroadcastsd	%xmm1, %ymm7	/* beta */
	xorl	%r10d, %r10d
	movq	%r13, %r11
.Lupdate_x_row:
	vbroadcastsd	(%rbx,%r10,8), %ymm8
	xorl	%eax, %eax		/* i */

	testq	%rdi, %rdi
	je	.Lupdate_x_scalar_test
.Lupdate_x_vector:
	vmovupd	(%r11,%rax,8), %ymm2
	vmulpd	%ymm7, %ymm2, %ymm2
	vmulpd	%ymm8, %ymm2, %ymm2
	vmovupd	(%r14,%rax,8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%rdi, %rax
	jb	.Lupdate_x_vector

.Lupdate_x_scalar_test:
	cmpq	%r12, %rax
	jae	.Lupdate_x_next_row
.Lupdate_x_scalar:
	vmovsd	(%r11,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vmovsd	(%r14,%rax,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lupdate_x_scalar

.Lupdate_x_next_row:
	incq	%r10
	leaq	(%r11,%r12,8), %r11
	cmpq	%r12, %r10
	jb	.Lupdate_x_row

	/* x[i] += z[i]. */
	movq	40(%rbp), %rdx		/* z */
	xorl	%eax, %eax
	testq	%rdi, %rdi
	je	.Ladd_z_scalar_test
.Ladd_z_vector:
	vmovupd	(%r14,%rax,8), %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)
	addq	$4, %rax
	cmpq	%rdi, %rax
	jb	.Ladd_z_vector

.Ladd_z_scalar_test:
	cmpq	%r12, %rax
	jae	.Ladd_z_done
.Ladd_z_scalar:
	vmovsd	(%r14,%rax,8), %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)
	incq	%rax
	cmpq	%r12, %rax
	jb	.Ladd_z_scalar
.Ladd_z_done:

	/*
	 * w[i] += alpha * A[i,j] * x[j].
	 * Keep w[i] in xmm2 throughout each row, preserving the specified
	 * accumulation order.  r10 = i, r11 = pointer to row A[i].
	 */
	xorl	%r10d, %r10d
	movq	%r13, %r11
.Lupdate_w_row:
	vmovsd	(%r15,%r10,8), %xmm2
	xorl	%eax, %eax		/* j */
.Lupdate_w_inner:
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmulsd	(%r14,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lupdate_w_inner

	vmovsd	%xmm2, (%r15,%r10,8)
	incq	%r10
	leaq	(%r11,%r12,8), %r11
	cmpq	%r12, %r10
	jb	.Lupdate_w_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
