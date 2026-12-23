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
	subq	$24, %rsp

	/* Spill alpha and beta, and preserve the long-lived arguments. */
	vmovsd	%xmm0, -48(%rbp)		/* alpha */
	vmovsd	%xmm1, -56(%rbp)		/* beta */
	movq	%rdi, %r12			/* n */
	movq	%rsi, %r13			/* A */
	movq	24(%rbp), %r14			/* x */
	movq	16(%rbp), %r15			/* w */

	movq	%r12, %rbx
	shlq	$3, %rbx			/* row stride = 8*n */
	movq	%r12, %r11
	andq	$-4, %r11			/* N4 = n & ~3 */

	/*
	 * Phase 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j].
	 */
	movq	%r13, %r10			/* current A row */
	xorl	%edi, %edi			/* i = 0 */
.Lphase1_rows:
	cmpq	%r12, %rdi
	jge	.Lphase1_done

	vbroadcastsd	(%rdx,%rdi,8), %ymm0	/* u1[i] */
	vbroadcastsd	(%r8,%rdi,8), %ymm1	/* u2[i] */
	xorl	%eax, %eax			/* j = 0 */

.Lphase1_vector:
	cmpq	%r11, %rax
	jge	.Lphase1_tail

	vmovupd	(%r10,%rax,8), %ymm2
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	(%r9,%rax,8), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10,%rax,8)

	addq	$4, %rax
	jmp	.Lphase1_vector

.Lphase1_tail:
	cmpq	%r12, %rax
	jge	.Lphase1_next_row

	vmovsd	(%r10,%rax,8), %xmm2
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	(%r9,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%rax,8)

	incq	%rax
	jmp	.Lphase1_tail

.Lphase1_next_row:
	addq	%rbx, %r10
	incq	%rdi
	jmp	.Lphase1_rows

.Lphase1_done:
	/*
	 * Phase 2: for each row i, add beta*A[i,j]*y[i] to x[j].
	 * This accumulates A^T*y while keeping A and x accesses contiguous.
	 */
	movq	%r13, %r10
	movq	32(%rbp), %rsi			/* y */
	vbroadcastsd	-56(%rbp), %ymm15	/* beta */
	xorl	%edi, %edi

.Lphase2_rows:
	cmpq	%r12, %rdi
	jge	.Lphase2_done

	vbroadcastsd	(%rsi,%rdi,8), %ymm0	/* y[i] */
	xorl	%eax, %eax

.Lphase2_vector:
	cmpq	%r11, %rax
	jge	.Lphase2_tail

	vmovupd	(%r10,%rax,8), %ymm1
	vmovupd	(%r14,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lphase2_vector

.Lphase2_tail:
	cmpq	%r12, %rax
	jge	.Lphase2_next_row

	vmovsd	(%r10,%rax,8), %xmm1
	vmovsd	(%r14,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)

	incq	%rax
	jmp	.Lphase2_tail

.Lphase2_next_row:
	addq	%rbx, %r10
	incq	%rdi
	jmp	.Lphase2_rows

.Lphase2_done:
	/* Add z to x exactly once. */
	movq	40(%rbp), %rsi			/* z */
	xorl	%eax, %eax

.Ladd_z_vector:
	cmpq	%r11, %rax
	jge	.Ladd_z_tail

	vmovupd	(%r14,%rax,8), %ymm0
	vmovupd	(%rsi,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Ladd_z_vector

.Ladd_z_tail:
	cmpq	%r12, %rax
	jge	.Lphase3_setup

	vmovsd	(%r14,%rax,8), %xmm0
	vmovsd	(%rsi,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)

	incq	%rax
	jmp	.Ladd_z_tail

.Lphase3_setup:
	/*
	 * Phase 3: w[i] += alpha * dot(A[i,:], x).
	 */
	vmovsd	-48(%rbp), %xmm15		/* alpha */
	movq	%r13, %r10
	xorl	%edi, %edi

.Lphase3_rows:
	cmpq	%r12, %rdi
	jge	.Lgemver_done

	vxorpd	%ymm0, %ymm0, %ymm0		/* vector dot accumulator */
	xorl	%eax, %eax

.Lphase3_vector:
	cmpq	%r11, %rax
	jge	.Lphase3_reduce

	vmovupd	(%r10,%rax,8), %ymm1
	vmovupd	(%r14,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lphase3_vector

.Lphase3_reduce:
	/* Reduce four double lanes to the low lane of XMM0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lphase3_tail:
	cmpq	%r12, %rax
	jge	.Lphase3_update_w

	vmovsd	(%r10,%rax,8), %xmm1
	vmovsd	(%r14,%rax,8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	jmp	.Lphase3_tail

.Lphase3_update_w:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	(%r15,%rdi,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rdi,8)

	addq	%rbx, %r10
	incq	%rdi
	jmp	.Lphase3_rows

.Lgemver_done:
	vzeroupper
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
