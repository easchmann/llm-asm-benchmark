	.text
	.globl	syrk
	.type	syrk, @function
	.p2align 4
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = m */
	movq	%rdx, %r14		/* r14 = current row of C */
	movq	%rcx, %rbp		/* rbp = base of A */
	movq	%rcx, %r15		/* r15 = current row A[i] */
	xorl	%ebx, %ebx		/* rbx = i */

	/* Make a two-lane copy of beta for the four-result kernel. */
	movapd	%xmm1, %xmm7
	unpcklpd %xmm7, %xmm7

.Lrow_loop:
	movq	%r14, %r8		/* r8 = &C[i*n] */
	movq	%rbp, %r9		/* r9 = &A[0] */
	leaq	1(%rbx), %rdi		/* rdi = i + 1 results in this row */

	/*
	 * Process four consecutive j values at once.  The two-vector
	 * accumulators retain the original increasing-k accumulation order
	 * independently for every C element.
	 */
.Lgroup4_test:
	cmpq	$4, %rdi
	jb	.Ltail_test

	movupd	0(%r8), %xmm2
	mulpd	%xmm7, %xmm2		/* C[j], C[j+1] times beta */
	movupd	16(%r8), %xmm3
	mulpd	%xmm7, %xmm3		/* C[j+2], C[j+3] times beta */

	movq	%r15, %r10		/* A[i] */
	leaq	(%r9,%r13,8), %r11	/* A[j+1] */
	leaq	(%r11,%r13,8), %rdx	/* A[j+2] */
	leaq	(%rdx,%r13,8), %rcx	/* A[j+3] */
	movq	%r13, %rsi		/* k count */

.Lgroup4_k:
	/* xmm4 = [alpha*A[i,k], alpha*A[i,k]] */
	movapd	%xmm0, %xmm4
	mulsd	(%r10), %xmm4
	unpcklpd %xmm4, %xmm4

	movsd	(%r9), %xmm5
	movhpd	(%r11), %xmm5
	mulpd	%xmm4, %xmm5
	addpd	%xmm5, %xmm2

	movsd	(%rdx), %xmm6
	movhpd	(%rcx), %xmm6
	mulpd	%xmm4, %xmm6
	addpd	%xmm6, %xmm3

	addq	$8, %r10
	addq	$8, %r9
	addq	$8, %r11
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rsi
	jne	.Lgroup4_k

	movupd	%xmm2, 0(%r8)
	movupd	%xmm3, 16(%r8)
	addq	$32, %r8
	subq	$4, %rdi

	/* After m steps, rcx is precisely the next group of four's A[j]. */
	movq	%rcx, %r9
	jmp	.Lgroup4_test

.Ltail_test:
	testq	%rdi, %rdi
	je	.Lrow_done

	/* At most three scalar results remain in the current row. */
.Ltail_j:
	movsd	(%r8), %xmm2
	mulsd	%xmm1, %xmm2
	movq	%r15, %r10
	movq	%r13, %rsi

.Ltail_k:
	movapd	%xmm0, %xmm3
	mulsd	(%r10), %xmm3		/* alpha * A[i,k] */
	mulsd	(%r9), %xmm3		/* ... * A[j,k] */
	addsd	%xmm3, %xmm2

	addq	$8, %r10
	addq	$8, %r9
	decq	%rsi
	jne	.Ltail_k

	movsd	%xmm2, (%r8)
	addq	$8, %r8
	decq	%rdi
	jne	.Ltail_j

.Lrow_done:
	leaq	(%r14,%r12,8), %r14	/* next row of C */
	leaq	(%r15,%r13,8), %r15	/* next row of A */
	incq	%rbx
	cmpq	%r12, %rbx
	jne	.Lrow_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
