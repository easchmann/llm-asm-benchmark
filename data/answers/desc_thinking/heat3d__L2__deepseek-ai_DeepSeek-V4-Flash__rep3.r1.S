/* heat3d.S — 3D heat stencil, two time steps per outer iteration */
	
	.text
	.globl heat3d
	.type heat3d, @function

/* Arguments:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *   
 *   n at least 3, tsteps >= 1
 */

heat3d:
	push	%rbp
	movq	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	movq	%rdi, %r13		/* tsteps */
	movq	%rsi, %r14		/* n */
	movq	%rdx, %r15		/* A */
	movq	%rcx, %r12		/* B */

	/* compute sizes */
	movq	%r14, %r10		/* n */
	imulq	%r14, %r14		/* r14 = n^2 */
	movq	%r14, %rbx		/* rbx = n^2 (stride for i) */
	imulq	%r10, %rbx		/* rbx = n^3 (total elements) */

	/* interior size = n-2 */
	leaq	-2(%r10), %r11		/* r11 = n-2 */

	/* loop over tsteps */
	movq	%r13, %rax
tloop:
	/* Step 1: B = A + 0.125*(D_i+D_j+D_k)A */
	/* Use r15=A, r12=B */
	movq	%r15, %rsi
	movq	%r12, %rdi

	/* loop i=1..n-2 */
	movq	$1, %rcx
i_loop1:
	cmpq	%r11, %rcx
	jg	done_i1

	/* loop j=1..n-2 */
	movq	$1, %rdx
j_loop1:
	cmpq	%r11, %rdx
	jg	done_j1

	/* loop k=1..n-2 */
	movq	$1, %r8
k_loop1:
	cmpq	%r11, %r8
	jg	done_k1

	/* compute index: ((i*n + j)*n + k) */
	movq	%rcx, %r9
	imulq	%r10, %r9
	addq	%rdx, %r9
	imulq	%r10, %r9
	addq	%r8, %r9

	/* load A[i][j][k] */
	movsd	(%r15,%r9,8), %xmm0

	/* D_i = A[i+1] - 2*A[i] + A[i-1] */
	movq	%r9, %rbx
	subq	%r14, %rbx			/* i-1 */
	movsd	(%r15,%rbx,8), %xmm1
	movq	%r9, %rbx
	addq	%r14, %rbx			/* i+1 */
	addsd	(%r15,%rbx,8), %xmm1
	subsd	%xmm0, %xmm1
	subsd	%xmm0, %xmm1

	/* D_j = A[j+1] - 2*A[j] + A[j-1] (j stride = n) */
	movq	%r9, %rbx
	subq	%r10, %rbx			/* j-1 */
	movsd	(%r15,%rbx,8), %xmm2
	movq	%r9, %rbx
	addq	%r10, %rbx			/* j+1 */
	addsd	(%r15,%rbx,8), %xmm2
	subsd	%xmm0, %xmm2
	subsd	%xmm0, %xmm2

	/* D_k = A[k+1] - 2*A[k] + A[k-1] (k stride = 1) */
	movq	%r9, %rbx
	decq	%rbx
	movsd	(%r15,%rbx,8), %xmm3
	movq	%r9, %rbx
	incq	%rbx
	addsd	(%r15,%rbx,8), %xmm3
	subsd	%xmm0, %xmm3
	subsd	%xmm0, %xmm3

	/* sum and scale */
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	.L125(%rip), %xmm1
	addsd	%xmm0, %xmm1

	/* store to B */
	movsd	%xmm1, (%r12,%r9,8)

	incq	%r8
	jmp	k_loop1
done_k1:
	incq	%rdx
	jmp	j_loop1
done_j1:
	incq	%rcx
	jmp	i_loop1
done_i1:

	/* Step 2: swap A and B for the second update */
	xchgq	%r15, %r12

	/* Repeat the same stencil with new source/dest */
	movq	%r15, %rsi
	movq	%r12, %rdi

	/* loop i=1..n-2 */
	movq	$1, %rcx
i_loop2:
	cmpq	%r11, %rcx
	jg	done_i2

	/* loop j=1..n-2 */
	movq	$1, %rdx
j_loop2:
	cmpq	%r11, %rdx
	jg	done_j2

	/* loop k=1..n-2 */
	movq	$1, %r8
k_loop2:
	cmpq	%r11, %r8
	jg	done_k2

	/* compute index */
	movq	%rcx, %r9
	imulq	%r10, %r9
	addq	%rdx, %r9
	imulq	%r10, %r9
	addq	%r8, %r9

	/* load B[i][j][k] (now source) */
	movsd	(%r15,%r9,8), %xmm0

	/* D_i */
	movq	%r9, %rbx
	subq	%r14, %rbx
	movsd	(%r15,%rbx,8), %xmm1
	movq	%r9, %rbx
	addq	%r14, %rbx
	addsd	(%r15,%rbx,8), %xmm1
	subsd	%xmm0, %xmm1
	subsd	%xmm0, %xmm1

	/* D_j */
	movq	%r9, %rbx
	subq	%r10, %rbx
	movsd	(%r15,%rbx,8), %xmm2
	movq	%r9, %rbx
	addq	%r10, %rbx
	addsd	(%r15,%rbx,8), %xmm2
	subsd	%xmm0, %xmm2
	subsd	%xmm0, %xmm2

	/* D_k */
	movq	%r9, %rbx
	decq	%rbx
	movsd	(%r15,%rbx,8), %xmm3
	movq	%r9, %rbx
	incq	%rbx
	addsd	(%r15,%rbx,8), %xmm3
	subsd	%xmm0, %xmm3
	subsd	%xmm0, %xmm3

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	.L125(%rip), %xmm1
	addsd	%xmm0, %xmm1

	/* store to A (now dest) */
	movsd	%xmm1, (%r12,%r9,8)

	incq	%r8
	jmp	k_loop2
done_k2:
	incq	%rdx
	jmp	j_loop2
done_j2:
	incq	%rcx
	jmp	i_loop2
done_i2:

	/* swap back to original order */
	xchgq	%r15, %r12

	decq	%rax
	jnz	tloop

	/* epilogue */
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.section .rodata
.L125:
	.double 0.125
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
