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
	andq	$-4, %r15		/* largest multiple of four not exceeding n */

	/*
	 * A[i,j] = (A[i,j] + u1[i] * v1[j]) + u2[i] * v2[j].
	 */
	movq	%rsi, %r13
	xorl	%r14d, %r14d
.Lupdate_A_row:
	cmpq	%rdi, %r14
	jge	.Lx_aty_init

	vbroadcastsd	(%rdx,%r14,8), %ymm2
	vbroadcastsd	(%r8,%r14,8), %ymm3
	xorl	%eax, %eax

.Lupdate_A_vector:
	cmpq	%r15, %rax
	jge	.Lupdate_A_tail

	vmovupd	(%rcx,%rax,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%r13,%rax,8), %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5

	vmovupd	(%r9,%rax,8), %ymm6
	vmulpd	%ymm3, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.Lupdate_A_vector

.Lupdate_A_tail:
	cmpq	%rdi, %rax
	jge	.Lupdate_A_next_row

	vmovsd	(%rcx,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r13,%rax,8), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5

	vmovsd	(%r9,%rax,8), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13,%rax,8)

	incq	%rax
	jmp	.Lupdate_A_tail

.Lupdate_A_next_row:
	incq	%r14
	leaq	0(,%rdi,8), %rax
	addq	%rax, %r13
	jmp	.Lupdate_A_row

	/*
	 * x[c] += beta * y[r] * A[r,c], accumulating over all rows r.
	 * This computes x += beta * A^T * y using the updated A.
	 */
.Lx_aty_init:
	movq	%rsi, %r13
	xorl	%r14d, %r14d

.Lx_aty_row:
	cmpq	%rdi, %r14
	jge	.Lx_add_z_init

	vmovsd	(%rbx,%r14,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	/* beta * y[r] */
	vbroadcastsd	%xmm2, %ymm2
	xorl	%eax, %eax

.Lx_aty_vector:
	cmpq	%r15, %rax
	jge	.Lx_aty_tail

	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.Lx_aty_vector

.Lx_aty_tail:
	cmpq	%rdi, %rax
	jge	.Lx_aty_next_row

	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%r11,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)

	incq	%rax
	jmp	.Lx_aty_tail

.Lx_aty_next_row:
	incq	%r14
	leaq	0(,%rdi,8), %rax
	addq	%rax, %r13
	jmp	.Lx_aty_row

	/* x[c] += z[c]. */
.Lx_add_z_init:
	xorl	%eax, %eax

.Lx_add_z_vector:
	cmpq	%r15, %rax
	jge	.Lx_add_z_tail

	vmovupd	(%r11,%rax,8), %ymm2
	vaddpd	(%r12,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r11,%rax,8)

	addq	$4, %rax
	jmp	.Lx_add_z_vector

.Lx_add_z_tail:
	cmpq	%rdi, %rax
	jge	.Lw_update_init

	vmovsd	(%r11,%rax,8), %xmm2
	vaddsd	(%r12,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r11,%rax,8)

	incq	%rax
	jmp	.Lx_add_z_tail

	/* w[i] += alpha * dot(A[i,:], x). */
.Lw_update_init:
	movq	%rsi, %r13
	xorl	%r14d, %r14d

.Lw_update_row:
	cmpq	%rdi, %r14
	jge	.Lgemver_done

	vxorpd	%ymm2, %ymm2, %ymm2
	xorl	%eax, %eax

.Ldot_vector:
	cmpq	%r15, %rax
	jge	.Ldot_reduce

	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	(%r11,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Ldot_vector

.Ldot_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Ldot_tail:
	cmpq	%rdi, %rax
	jge	.Ldot_finish

	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	(%r11,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%rax
	jmp	.Ldot_tail

.Ldot_finish:
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r10,%r14,8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%r14,8)

	incq	%r14
	leaq	0(,%rdi,8), %rax
	addq	%rax, %r13
	jmp	.Lw_update_row

.Lgemver_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
