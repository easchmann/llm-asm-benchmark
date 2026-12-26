/* mvt: x86-64 assembly implementation
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 * 
 * Arguments (System V AMD64 ABI):
 *   rdi = n
 *   rsi = x1
 *   rdx = x2
 *   rcx = y_1
 *   r8  = y_2
 *   r9  = A
 */

	.text
	.globl mvt
	.type mvt, @function

mvt:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	
	/* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */
	
	mov	%rdi, %r10		/* r10 = n */
	mov	%rsi, %r11		/* r11 = x1 */
	mov	%rdx, %r12		/* r12 = x2 */
	mov	%rcx, %r13		/* r13 = y_1 */
	mov	%r8, %r14		/* r14 = y_2 */
	mov	%r9, %r15		/* r15 = A */
	
	cmp	$0, %r10
	jle	.done
	
	/* Part 1: x1 += A * y_1
	 * For each i from 0 to n-1:
	 *   x1[i] += dot(A[i*n..i*n+n-1], y_1[0..n-1])
	 */
	
	xor	%rbx, %rbx		/* rbx = i (row index) */
.loop_i:
	cmp	%rbx, %r10
	jge	.end_loop_i
	
	/* Compute dot product of row i with y_1 */
	xorpd	%xmm0, %xmm0	/* accumulator = 0.0 */
	
	xor	%rax, %rax		/* rax = j (column index) */
.loop_j1:
	cmp	%rax, %r10
	jge	.end_loop_j1
	
	/* A[i*n + j] */
	mov	%rbx, %rcx
	imul	%r10, %rcx		/* rcx = i*n */
	add	%rax, %rcx		/* rcx = i*n + j */
	shl	$3, %rcx		/* rcx = (i*n + j) * 8 */
	movsd	(%r15, %rcx), %xmm1	/* xmm1 = A[i*n+j] */
	
	/* y_1[j] */
	mov	%rax, %rcx
	shl	$3, %rcx		/* rcx = j * 8 */
	movsd	(%r13, %rcx), %xmm2	/* xmm2 = y_1[j] */
	
	/* multiply and add */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	
	inc	%rax
	jmp	.loop_j1
	
.end_loop_j1:
	/* x1[i] += accumulator */
	mov	%rbx, %rcx
	shl	$3, %rcx		/* rcx = i * 8 */
	movsd	(%r11, %rcx), %xmm1	/* load x1[i] */
	addsd	%xmm0, %xmm1		/* add accumulator */
	movsd	%xmm1, (%r11, %rcx)	/* store back */
	
	inc	%rbx
	jmp	.loop_i
	
.end_loop_i:
	
	/* Part 2: x2 += A^T * y_2
	 * For each i from 0 to n-1:
	 *   x2[i] += dot(A[0..n-1][i], y_2[0..n-1])
	 *   which is: x2[i] += sum over k: A[k*n + i] * y_2[k]
	 */
	
	xor	%rbx, %rbx		/* rbx = i (column index for A^T) */
.loop_i2:
	cmp	%rbx, %r10
	jge	.end_loop_i2
	
	/* Compute dot product of column i of A with y_2 */
	xorpd	%xmm0, %xmm0	/* accumulator = 0.0 */
	
	xor	%rax, %rax		/* rax = k (row index) */
.loop_k:
	cmp	%rax, %r10
	jge	.end_loop_k
	
	/* A[k*n + i] */
	mov	%rax, %rcx
	imul	%r10, %rcx		/* rcx = k*n */
	add	%rbx, %rcx		/* rcx = k*n + i */
	shl	$3, %rcx		/* rcx = (k*n + i) * 8 */
	movsd	(%r15, %rcx), %xmm1	/* xmm1 = A[k*n+i] */
	
	/* y_2[k] */
	mov	%rax, %rcx
	shl	$3, %rcx		/* rcx = k * 8 */
	movsd	(%r14, %rcx), %xmm2	/* xmm2 = y_2[k] */
	
	/* multiply and add */
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	
	inc	%rax
	jmp	.loop_k
	
.end_loop_k:
	/* x2[i] += accumulator */
	mov	%rbx, %rcx
	shl	$3, %rcx		/* rcx = i * 8 */
	movsd	(%r12, %rcx), %xmm1	/* load x2[i] */
	addsd	%xmm0, %xmm1		/* add accumulator */
	movsd	%xmm1, (%r12, %rcx)	/* store back */
	
	inc	%rbx
	jmp	.loop_i2
	
.end_loop_i2:

.done:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	
	.size mvt, .-mvt
