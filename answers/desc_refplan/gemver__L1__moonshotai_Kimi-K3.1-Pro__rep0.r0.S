	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Stack arguments, adjusted for the return address and five pushes. */
	movq	48(%rsp), %r10		/* w */
	movq	56(%rsp), %r11		/* x */
	movq	64(%rsp), %rbx		/* y */
	movq	72(%rsp), %r12		/* z */

	movq	%rdi, %r15
	andq	$-4, %r15		/* vectorized column limit */

	/* A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]. */
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.Lupdate_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm4
	vbroadcastsd	(%r8,%r14,8), %ymm5

	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Lupdate_tail
.Lupdate_vector:
	vmovupd	(%r13,%rax,8), %ymm2
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm4, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	(%r9,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm5, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lupdate_vector

.Lupdate_tail:
	cmpq	%rdi, %rax
	jae	.Lupdate_next_row
.Lupdate_scalar:
	vmovsd	(%r13,%rax,8), %xmm2
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%r9,%rax,8), %xmm3
	vmulsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lupdate_scalar

.Lupdate_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lupdate_row

	/* Process updated A row by row: x[c] += beta*y[r]*A[r][c]. */
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.Lx_row:
	vmovsd	(%rbx,%r14,8), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vbroadcastsd	%xmm6, %ymm6

	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Lx_tail
.Lx_vector:
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	%ymm6, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lx_vector

.Lx_tail:
	cmpq	%rdi, %rax
	jae	.Lx_next_row
.Lx_scalar:
	vmovsd	(%r11,%rax,8), %xmm2
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm6, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lx_scalar

.Lx_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lx_row

	/* x[i] += z[i]. */
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Laddz_tail
.Laddz_vector:
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%r12,%rax,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Laddz_vector

.Laddz_tail:
	cmpq	%rdi, %rax
	jae	.Ldot_begin
.Laddz_scalar:
	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Laddz_scalar

	/* w[i] += alpha * dot(A[i][:], x). */
.Ldot_begin:
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.Lw_row:
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jae	.Ldot_reduce
.Lw_vector:
	vmovupd	(%r13,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r15, %rax
	jb	.Lw_vector

.Ldot_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	cmpq	%rdi, %rax
	jae	.Ldot_finish
.Lw_scalar:
	vmovsd	(%r13,%rax,8), %xmm3
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lw_scalar

.Ldot_finish:
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r10,%r14,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)

	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jb	.Lw_row

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
