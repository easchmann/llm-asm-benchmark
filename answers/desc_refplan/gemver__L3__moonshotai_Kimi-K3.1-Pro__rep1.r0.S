	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Stack arguments after the five pushes. */
	movq	48(%rsp), %r10		/* w */
	movq	56(%rsp), %r11		/* x */
	movq	64(%rsp), %rbx		/* y */
	movq	72(%rsp), %r12		/* z */

	movq	%rdi, %r15
	andq	$-4, %r15		/* vectorized column count */

	/*
	 * A[i][j] = (A[i][j] + u1[i] * v1[j]) + u2[i] * v2[j]
	 */
	xorl	%r14d, %r14d
	movq	%rsi, %r13
.Lupdate_A_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm2
	vbroadcastsd	(%r8,%r14,8), %ymm3
	xorl	%eax, %eax

.Lupdate_A_vector:
	cmpq	%r15, %rax
	jae	.Lupdate_A_scalar
	vmovupd	(%r13,%rax,8), %ymm4
	vmovupd	(%rcx,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	(%r9,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm3, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_A_vector

.Lupdate_A_scalar:
	cmpq	%rdi, %rax
	jae	.Lupdate_A_next_row
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lupdate_A_scalar

.Lupdate_A_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lupdate_A_row

	/*
	 * For each row r, add beta * y[r] * A[r][c] to x[c].
	 * Together, these rows compute x += beta * A^T * y.
	 */
	xorl	%r14d, %r14d
	movq	%rsi, %r13
.Ltranspose_row:
	vmovsd	(%rbx,%r14,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax

.Ltranspose_vector:
	cmpq	%r15, %rax
	jae	.Ltranspose_scalar
	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ltranspose_vector

.Ltranspose_scalar:
	cmpq	%rdi, %rax
	jae	.Ltranspose_next_row
	vmovsd	(%r13,%rax,8), %xmm3
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.Ltranspose_scalar

.Ltranspose_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Ltranspose_row

	/* x += z */
	xorl	%eax, %eax
.Ladd_z_vector:
	cmpq	%r15, %rax
	jae	.Ladd_z_scalar
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r12,%rax,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ladd_z_vector

.Ladd_z_scalar:
	cmpq	%rdi, %rax
	jae	.Ladd_z_done
	vmovsd	(%r11,%rax,8), %xmm2
	vmovsd	(%r12,%rax,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	jmp	.Ladd_z_scalar

.Ladd_z_done:
	/*
	 * For each row i, form dot = A[i][:] * x, then
	 * w[i] += alpha * dot.
	 */
	xorl	%r14d, %r14d
	movq	%rsi, %r13
.Lmatvec_row:
	xorl	%eax, %eax
	vxorpd	%ymm2, %ymm2, %ymm2

.Lmatvec_vector:
	cmpq	%r15, %rax
	jae	.Lmatvec_reduce
	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lmatvec_vector

.Lmatvec_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lmatvec_scalar:
	cmpq	%rdi, %rax
	jae	.Lmatvec_finish_row
	vmovsd	(%r13,%rax,8), %xmm3
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lmatvec_scalar

.Lmatvec_finish_row:
	vmovsd	(%r10,%r14,8), %xmm3
	vmulsd	%xmm2, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)

	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lmatvec_row

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
