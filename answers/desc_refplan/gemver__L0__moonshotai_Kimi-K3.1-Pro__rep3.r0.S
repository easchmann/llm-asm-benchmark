	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Stack arguments, adjusted for the five pushes above. */
	movq	48(%rsp), %r10		/* w */
	movq	56(%rsp), %r11		/* x */
	movq	64(%rsp), %rbx		/* y */
	movq	72(%rsp), %r12		/* z */

	movq	%rdi, %r15
	andq	$-4, %r15		/* largest multiple of four <= n */

	/*
	 * Step 1:
	 * A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j].
	 */
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.Lgemver_a_row:
	vbroadcastsd	(%rdx,%r14,8), %ymm2
	vbroadcastsd	(%r8,%r14,8), %ymm3
	xorl	%eax, %eax

	cmpq	%r15, %rax
	jge	.Lgemver_a_tail
.Lgemver_a_vector:
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	(%r9,%rax,8), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lgemver_a_vector

.Lgemver_a_tail:
	cmpq	%rdi, %rax
	jge	.Lgemver_a_next_row
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%rax,8), %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Lgemver_a_tail

.Lgemver_a_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lgemver_a_row

	/*
	 * Step 2:
	 * Traverse A by rows, updating x[c] with beta*y[r]*A[r][c].
	 * First construct a four-lane broadcast of beta using AVX.
	 */
	vmovddup	%xmm1, %xmm7
	vinsertf128	$1, %xmm7, %ymm7, %ymm7

	movq	%rsi, %r13
	xorl	%r14d, %r14d
.Lgemver_x_row:
	vbroadcastsd	(%rbx,%r14,8), %ymm2
	vmulpd	%ymm7, %ymm2, %ymm2	/* beta * y[r] */
	xorl	%eax, %eax

	cmpq	%r15, %rax
	jge	.Lgemver_x_tail
.Lgemver_x_vector:
	vmovupd	(%r11,%rax,8), %ymm3
	vmulpd	(%r13,%rax,8), %ymm2, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lgemver_x_vector

.Lgemver_x_tail:
	cmpq	%rdi, %rax
	jge	.Lgemver_x_next_row
	vmovsd	(%r11,%rax,8), %xmm3
	vmulsd	(%r13,%rax,8), %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r11,%rax,8)
	incq	%rax
	jmp	.Lgemver_x_tail

.Lgemver_x_next_row:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lgemver_x_row

	/* Step 3: x[c] += z[c]. */
	xorl	%eax, %eax
	cmpq	%r15, %rax
	jge	.Lgemver_z_tail
.Lgemver_z_vector:
	vmovupd	(%r11,%rax,8), %ymm2
	vaddpd	(%r12,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lgemver_z_vector

.Lgemver_z_tail:
	cmpq	%rdi, %rax
	jge	.Lgemver_w_initialize
	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)
	incq	%rax
	jmp	.Lgemver_z_tail

	/*
	 * Step 4:
	 * Form each row's dot product with x, then perform
	 * w[i] += alpha * dot_product.
	 */
.Lgemver_w_initialize:
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.Lgemver_w_row:
	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax

	cmpq	%r15, %rax
	jge	.Lgemver_w_reduce
.Lgemver_w_vector:
	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	(%r11,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	cmpq	%r15, %rax
	jl	.Lgemver_w_vector

.Lgemver_w_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lgemver_w_tail:
	cmpq	%rdi, %rax
	jge	.Lgemver_w_finish
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	(%r11,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%rax
	jmp	.Lgemver_w_tail

.Lgemver_w_finish:
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%r10,%r14,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%r14,8)

	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	cmpq	%rdi, %r14
	jl	.Lgemver_w_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
