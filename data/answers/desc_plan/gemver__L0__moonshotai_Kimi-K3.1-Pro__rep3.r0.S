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

	/* Persistent values. */
	movq	%rdi, %rbx
	salq	$3, %rbx			/* rbx = row stride in bytes */
	movq	%rdi, %r12
	andq	$-4, %r12			/* r12 = n rounded down to a multiple of 4 */
	movq	24(%rbp), %r13			/* x */
	movq	32(%rbp), %r14			/* y */
	movq	40(%rbp), %r15			/* z */

	/*
	 * Phase 1:
	 * A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j].
	 */
	movq	%rsi, %rax
	xorl	%r10d, %r10d
.Lphase1_outer:
	cmpq	%rdi, %r10
	jge	.Lphase2_init

	vbroadcastsd	(%rdx,%r10,8), %ymm2	/* u1[i] */
	vbroadcastsd	(%r8,%r10,8), %ymm3	/* u2[i] */
	xorl	%r11d, %r11d

.Lphase1_vector:
	cmpq	%r12, %r11
	jge	.Lphase1_tail

	vmovupd	(%rax,%r11,8), %ymm4
	vmulpd	(%rcx,%r11,8), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	(%r9,%r11,8), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rax,%r11,8)

	addq	$4, %r11
	jmp	.Lphase1_vector

.Lphase1_tail:
	cmpq	%rdi, %r11
	jge	.Lphase1_row_done

	vmovsd	(%rax,%r11,8), %xmm4
	vmulsd	(%rcx,%r11,8), %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmulsd	(%r9,%r11,8), %xmm3, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax,%r11,8)

	incq	%r11
	jmp	.Lphase1_tail

.Lphase1_row_done:
	addq	%rbx, %rax
	incq	%r10
	jmp	.Lphase1_outer

	/*
	 * Phase 2, with the independent loops interchanged:
	 * for each row j, add beta*A[j,i]*y[j] to x[i].
	 */
.Lphase2_init:
	vbroadcastsd	%xmm1, %ymm2		/* beta */
	movq	%rsi, %rax
	xorl	%r10d, %r10d

.Lphase2_outer:
	cmpq	%rdi, %r10
	jge	.Lphase3_init

	vbroadcastsd	(%r14,%r10,8), %ymm3	/* y[j] */
	xorl	%r11d, %r11d

.Lphase2_vector:
	cmpq	%r12, %r11
	jge	.Lphase2_tail

	vmovupd	(%r13,%r11,8), %ymm4
	vmovupd	(%rax,%r11,8), %ymm5
	vmulpd	%ymm5, %ymm2, %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%r11,8)

	addq	$4, %r11
	jmp	.Lphase2_vector

.Lphase2_tail:
	cmpq	%rdi, %r11
	jge	.Lphase2_row_done

	vmovsd	(%r13,%r11,8), %xmm4
	vmovsd	(%rax,%r11,8), %xmm5
	vmulsd	%xmm5, %xmm1, %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%r11,8)

	incq	%r11
	jmp	.Lphase2_tail

.Lphase2_row_done:
	addq	%rbx, %rax
	incq	%r10
	jmp	.Lphase2_outer

	/* Phase 3: x[i] = x[i] + z[i]. */
.Lphase3_init:
	xorl	%r10d, %r10d

.Lphase3_vector:
	cmpq	%r12, %r10
	jge	.Lphase3_tail

	vmovupd	(%r13,%r10,8), %ymm2
	vaddpd	(%r15,%r10,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r10,8)

	addq	$4, %r10
	jmp	.Lphase3_vector

.Lphase3_tail:
	cmpq	%rdi, %r10
	jge	.Lphase4_init

	vmovsd	(%r13,%r10,8), %xmm2
	vaddsd	(%r15,%r10,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r10,8)

	incq	%r10
	jmp	.Lphase3_tail

	/*
	 * Phase 4:
	 * w[i] = w[i] + sum_j alpha*A[i,j]*x[j].
	 */
.Lphase4_init:
	movq	16(%rbp), %r15			/* z is dead; r15 = w */
	vbroadcastsd	%xmm0, %ymm2		/* alpha */
	movq	%rsi, %rax
	xorl	%r10d, %r10d

.Lphase4_outer:
	cmpq	%rdi, %r10
	jge	.Ldone

	vxorpd	%ymm3, %ymm3, %ymm3
	xorl	%r11d, %r11d

.Lphase4_vector:
	cmpq	%r12, %r11
	jge	.Lphase4_reduce

	vmovupd	(%rax,%r11,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm4
	vmulpd	(%r13,%r11,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$4, %r11
	jmp	.Lphase4_vector

.Lphase4_reduce:
	vextractf128	$1, %ymm3, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

.Lphase4_tail:
	cmpq	%rdi, %r11
	jge	.Lphase4_store

	vmovsd	(%rax,%r11,8), %xmm4
	vmulsd	%xmm4, %xmm0, %xmm4
	vmulsd	(%r13,%r11,8), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3

	incq	%r11
	jmp	.Lphase4_tail

.Lphase4_store:
	vmovsd	(%r15,%r10,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%r10,8)

	addq	%rbx, %rax
	incq	%r10
	jmp	.Lphase4_outer

.Ldone:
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
