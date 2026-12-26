	.text
	.globl	gemver
	.type	gemver, @function

/*
 * Register arguments on entry:
 *   rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
 *   xmm0 = alpha, xmm1 = beta
 * Stack arguments, relative to rbp after the prologue:
 *   16(rbp) = w, 24(rbp) = x, 32(rbp) = y, 40(rbp) = z
 */
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Keep n and the phase-one array pointers in long-lived registers. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A, preserved as the matrix base */
	movq	%rdx, %r14		/* current u1 element */
	movq	%rcx, %r15		/* v1 base */
	movq	%r8, %rbx		/* current u2 element */

	/*
	 * Phase 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j].
	 * rsi is the current row base; r10 is the number of rows left.
	 */
	movq	%r13, %rsi
	movq	%r12, %r10

.Lupdate_a_row:
	vbroadcastsd	(%r14), %ymm2	/* u1[i] */
	vbroadcastsd	(%rbx), %ymm3	/* u2[i] */

	movq	%rsi, %rax		/* current A element */
	movq	%r15, %rdi		/* current v1 element */
	movq	%r9, %rcx		/* current v2 element */
	movq	%r12, %r11		/* elements left in this row */

	cmpq	$4, %r11
	jb	.Lupdate_a_tail_test

.Lupdate_a_vector:
	vmovupd	(%rdi), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5

	vmovupd	(%rax), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%rax)

	addq	$32, %rax
	addq	$32, %rdi
	addq	$32, %rcx
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Lupdate_a_vector

.Lupdate_a_tail_test:
	testq	%r11, %r11
	jz	.Lupdate_a_row_done

.Lupdate_a_tail:
	vmovsd	(%rdi), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%rcx), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5

	vmovsd	(%rax), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%rax)

	addq	$8, %rax
	addq	$8, %rdi
	addq	$8, %rcx
	decq	%r11
	jnz	.Lupdate_a_tail

.Lupdate_a_row_done:
	movq	%r12, %rdx
	salq	$3, %rdx
	addq	%rdx, %rsi		/* advance one matrix row */
	addq	$8, %r14
	addq	$8, %rbx
	decq	%r10
	jnz	.Lupdate_a_row

	/*
	 * Phase 2, first part: accumulate beta*A^T*y into x.
	 * Processing one A row at a time updates four consecutive x elements
	 * in the vector loop. r8 remains the base of x throughout.
	 */
	movq	24(%rbp), %r8		/* x */
	movq	32(%rbp), %rbx		/* current y element */
	movq	%r13, %rsi		/* current A row base */
	movq	%r12, %r10		/* rows left */

.Lupdate_x_row:
	/* xmm2 = beta*y[i], then broadcast it for the vector loop. */
	vmulsd	(%rbx), %xmm1, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	movq	%rsi, %rax		/* current A element */
	movq	%r8, %rdi		/* current x element */
	movq	%r12, %r11

	cmpq	$4, %r11
	jb	.Lupdate_x_tail_test

.Lupdate_x_vector:
	vmovupd	(%rax), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%rdi), %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi)

	addq	$32, %rax
	addq	$32, %rdi
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Lupdate_x_vector

.Lupdate_x_tail_test:
	testq	%r11, %r11
	jz	.Lupdate_x_row_done

.Lupdate_x_tail:
	vmulsd	(%rax), %xmm2, %xmm3
	vaddsd	(%rdi), %xmm3, %xmm3
	vmovsd	%xmm3, (%rdi)

	addq	$8, %rax
	addq	$8, %rdi
	decq	%r11
	jnz	.Lupdate_x_tail

.Lupdate_x_row_done:
	movq	%r12, %rdx
	salq	$3, %rdx
	addq	%rdx, %rsi
	addq	$8, %rbx
	decq	%r10
	jnz	.Lupdate_x_row

	/* Finish phase 2 by adding z to every element of x. */
	movq	40(%rbp), %rdx		/* z */
	movq	%r8, %rax		/* x */
	movq	%r12, %r11

	cmpq	$4, %r11
	jb	.Ladd_z_tail_test

.Ladd_z_vector:
	vmovupd	(%rax), %ymm2
	vaddpd	(%rdx), %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)

	addq	$32, %rax
	addq	$32, %rdx
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Ladd_z_vector

.Ladd_z_tail_test:
	testq	%r11, %r11
	jz	.Lphase3_setup

.Ladd_z_tail:
	vmovsd	(%rax), %xmm2
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)

	addq	$8, %rax
	addq	$8, %rdx
	decq	%r11
	jnz	.Ladd_z_tail

	/*
	 * Phase 3: w[i] += alpha * dot(A[i,:], x).
	 * Each row uses a four-lane accumulator, followed by a horizontal
	 * reduction and a scalar tail.
	 */
.Lphase3_setup:
	movq	16(%rbp), %r14		/* current w element */
	movq	%r13, %rsi		/* current A row base */
	movq	%r12, %r10		/* rows left */

.Lupdate_w_row:
	vxorpd	%ymm2, %ymm2, %ymm2
	movq	%rsi, %rax		/* current A element */
	movq	%r8, %rdi		/* current x element */
	movq	%r12, %r11

	cmpq	$4, %r11
	jb	.Ldot_reduce

.Ldot_vector:
	vmovupd	(%rax), %ymm3
	vmulpd	(%rdi), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$32, %rax
	addq	$32, %rdi
	subq	$4, %r11
	cmpq	$4, %r11
	jae	.Ldot_vector

.Ldot_reduce:
	/* xmm2 = sum of the four lanes of ymm2. */
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vunpckhpd	%xmm2, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	testq	%r11, %r11
	jz	.Ldot_done

.Ldot_tail:
	vmovsd	(%rax), %xmm3
	vmulsd	(%rdi), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	addq	$8, %rax
	addq	$8, %rdi
	decq	%r11
	jnz	.Ldot_tail

.Ldot_done:
	vmulsd	%xmm0, %xmm2, %xmm2	/* alpha * dot product */
	vaddsd	(%r14), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14)

	addq	$8, %r14
	movq	%r12, %rdx
	salq	$3, %rdx
	addq	%rdx, %rsi
	decq	%r10
	jnz	.Lupdate_w_row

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
