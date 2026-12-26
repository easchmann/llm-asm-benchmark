/* axpy: y[i] = a * x[i] + y[i] for i = 0..n-1 */
	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	/* System V AMD64:
	   rdi = n (long)
	   xmm0 = a (double)
	   rsi = x (const double*)
	   rdx = y (double*)
	*/

	/* Handle odd n: process first element with scalar code */
	mov	%rdi, %rcx
	and	$1, %ecx		/* n % 2 */
	je	.Lbp_loop_begin		/* if n even, skip scalar */

	/* Scalar: y[0] = a * x[0] + y[0] */
	movsd	(%rsi), %xmm1		/* load x[0] */
	mulsd	%xmm0, %xmm1		/* a * x[0] */
	addsd	(%rdx), %xmm1		/* + y[0] */
	movsd	%xmm1, (%rdx)		/* store to y[0] */

	/* Advance pointers and decrement n */
	add	$8, %rsi		/* skip one double */
	add	$8, %rdx
	dec	%rdi			/* n -= 1 */

.Lbp_loop_begin:
	/* Now n is even. Process 2 doubles per iteration using SSE2 */
	test	%rdi, %rdi
	jz	.Ldone			/* no elements left */

	/* Broadcast a to both lanes of xmm0: xmm0 = [a, a] */
	unpcklpd	%xmm0, %xmm0

	mov	%rdi, %rcx
	shr	$1, %rcx		/* number of 2-element blocks */

.Lbp_loop:
	/* Load two x and two y values */
	movupd	(%rsi), %xmm1		/* x[i], x[i+1] */
	movupd	(%rdx), %xmm2		/* y[i], y[i+1] */

	/* Compute a*x + y for both lanes */
	mulpd	%xmm0, %xmm1		/* a * x */
	addpd	%xmm2, %xmm1		/* + y */

	/* Store result */
	movupd	%xmm1, (%rdx)

	/* Advance to next pair */
	add	$16, %rsi		/* 2 doubles = 16 bytes */
	add	$16, %rdx
	dec	%rcx
	jne	.Lbp_loop

.Ldone:
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
