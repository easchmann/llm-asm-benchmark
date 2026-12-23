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
	subq	$8, %rsp

	movq	%rdi, %r13		/* tsteps */
	movq	%rsi, %r14		/* n */
	movq	%rdx, %r15		/* A */
	movq	%rcx, %r12		/* B */

	/* compute inner block sizes */
	leaq	-2(%r14), %rbx		/* interior size = n-2 */
	imulq	%r14, %r14		/* n^2 for stride within face */
	movq	%r14, %r10		/* n^2 */
	imulq	%rbx, %r10		/* n^2 * (n-2) = inner slab size */

	/* indexes: 
	 *  we iterate slice by slice: i from 1 to n-2
	 *  each slice: (j,k) from 1..n-2 
	 *  We'll do pointer arithmetic with i,j,k offsets.
	 */

	movq	%r13, %rax		/* loop counter for tsteps */
	tloop:
	/* --------------------  step 1: B = A + 0.125 (D_i + D_j + D_k) A */
	/* inner triple loop: i,j,k interior */
	leaq	1(%r14), %r8		/* offset to i=1 row: n^2 + n + 1 */
	leaq	(%r15,%r8,8), %r9	/* A pointer to (1,0,0) + 1 */
	leaq	(%r12,%r8,8), %r11	/* B pointer */
	movq	%rbx, %rcx		/* i count */

	/* loop over i: */
	i_loop:
	movq	%rbx, %rdx		/* j count */
	leaq	(%r9), %rsi		/* row ptr (i,1,1) */
	leaq	(%r11), %rdi		/* B row ptr */
	j_loop:
	movq	%rbx, %rcx2		/* k count */
	leaq	(%rsi), %r8		/* ptr to (i,j,1) */
	leaq	(%rdi), %r9		/* B ptr */
	k_loop:
	/* load A[i][j][k], A[i+1][j][k], A[i-1][j][k],
	 *      A[i][j+1][k], A[i][j-1][k],
	 *      A[i][j][k+1], A[i][j][k-1] */
	movsd	(%r8), %xmm0		/* A[i][j][k] */
	movsd	8(%r8), %xmm1		/* A[i+1][j][k] */
	movsd	-8(%r8), %xmm2		/* A[i-1][j][k] */
	addsd	%xmm2, %xmm1
	subsd	%xmm0, %xmm1
	subsd	%xmm0, %xmm1		/* D_i = A[i+1] - 2*A[i] + A[i-1] */

	movsd	(%r8, %r10, 8), %xmm3	/* A[i][j+1][k] */
	movsd	(%r8, %r10, -8), %xmm4	/* A[i][j-1][k] */
	addsd	%xmm4, %xmm3
	subsd	%xmm0, %xmm3
	subsd	%xmm0, %xmm3		/* D_j */

	movsd	1(%r8), %xmm5		/* A[i][j][k+1] */
	movsd	-1(%r8), %xmm6		/* A[i][j][k-1] */
	addsd	%xmm6, %xmm5
	subsd	%xmm0, %xmm5
	subsd	%xmm0, %xmm5		/* D_k */

	/* sum of D's */
	addsd	%xmm3, %xmm1
	addsd	%xmm5, %xmm1
	mulsd	.L125(%rip), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9)		/* store to B */

	incq	%r8
	incq	%r9
	decq	%rcx2
	jnz	k_loop

	addq	%r10, %rsi		/* j+1 */
	addq	%r10, %rdi
	decq	%rdx
	jnz	j_loop

	addq	%r10, %r9		/* next i face */
	addq	%r10, %r11
	decq	%rcx
	jnz	i_loop

	/* --------------------  step 2: A = B + same stencil applied to B */
	/* swap pointers: use B as source, A as dest */
	xchgq	%r15, %r12

	/* repeat similar inner loop, using r15 = source, r12 = dest */
	leaq	1(%r14), %r8
	leaq	(%r15,%r8,8), %r9
	leaq	(%r12,%r8,8), %r11
	movq	%rbx, %rcx

	i_loop2:
	movq	%rbx, %rdx
	leaq	(%r9), %rsi
	leaq	(%r11), %rdi
	j_loop2:
	movq	%rbx, %rcx2
	leaq	(%rsi), %r8
	leaq	(%rdi), %r9
	k_loop2:
	movsd	(%r8), %xmm0
	movsd	8(%r8), %xmm1
	movsd	-8(%r8), %xmm2
	addsd	%xmm2, %xmm1
	subsd	%xmm0, %xmm1
	subsd	%xmm0, %xmm1

	movsd	(%r8, %r10, 8), %xmm3
	movsd	(%r8, %r10, -8), %xmm4
	addsd	%xmm4, %xmm3
	subsd	%xmm0, %xmm3
	subsd	%xmm0, %xmm3

	movsd	1(%r8), %xmm5
	movsd	-1(%r8), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm0, %xmm5
	subsd	%xmm0, %xmm5

	addsd	%xmm3, %xmm1
	addsd	%xmm5, %xmm1
	mulsd	.L125(%rip), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9)

	incq	%r8
	incq	%r9
	decq	%rcx2
	jnz	k_loop2

	addq	%r10, %rsi
	addq	%r10, %rdi
	decq	%rdx
	jnz	j_loop2

	addq	%r10, %r9
	addq	%r10, %r11
	decq	%rcx
	jnz	i_loop2

	/* swap back to original order for next iteration */
	xchgq	%r15, %r12

	decq	%rax
	jnz	tloop

	/* epilogue */
	addq	$8, %rsp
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
