/*
 * gesummv — x86-64 System V, GNU assembler (AT&T syntax), SSE2 only.
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * For each row i:
 *     tmp[i] = sum_j A[i][j] * x[j]
 *     y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * Implementation notes:
 * This is a deliberately conservative implementation.  The previous
 * attempt used 256-bit AVX accumulation plus a vhaddpd-based ...
 * horizontal reduction, and produced wrong y values.  To eliminate
 * every possible vector-lane/reduction pitfall (haddpd's duplicated
 * in-lane pairing, operand-order subtleties of three-operand VEX
 * forms, etc.), this version computes both dot products with plain
 * scalar SSE2 ops (movsd/mulsd/addsd).  Each row still makes a single
 * pass over A-row, B-row and x, computing both dot products together,
 * so memory traffic is what matters asymptotically anyway.
 *
 * System V AMD64 argument mapping:
 *   n    -> rdi        alpha -> xmm0        beta -> xmm1
 *   A    -> rsi        B     -> rdx         tmp  -> rcx
 *   x    -> r8         y     -> r9
 *
 * Register usage inside the function:
 *   rdi : n, kept unmodified (inner-loop element bound)
 *   r8  : x base pointer, never changes
 *   r10 : current A row pointer   (advanced by 8*n bytes per row)
 *   r11 : current B row pointer   (advanced by 8*n bytes per row)
 *   r12 : current tmp element ptr (advanced by 8 bytes per row)
 *   r13 : current y element ptr   (advanced by 8 bytes per row)
 *   r14 : rows-remaining counter
 *   rbx : row stride in bytes = 8*n
 *   rax : inner loop index j
 *   xmm0: alpha  (preserved for the whole function; no calls are made)
 *   xmm1: beta   (preserved for the whole function; no calls are made)
 *   xmm2: element scratch
 *   xmm4: dot(A[i], x) accumulator
 *   xmm5: dot(B[i], x) accumulator
 *
 * Callee-saved registers used: rbx, r12, r13, r14 (pushed in prologue,
 * popped in reverse order in the epilogue).  All xmm registers used are
 * call-clobbered anyway; nothing is called, and xmm0/xmm1 are simply
 * not touched by the inner loops.
 */

	.text
	.globl	gesummv
	.type	gesummv, @function
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	/* Establish the per-row/per-element pointers and constants */
	movq	%rsi, %r10		/* r10 = A (current row ptr)    */
	movq	%rdx, %r11		/* r11 = B (current row ptr)    */
	movq	%rcx, %r12		/* r12 = tmp (element i ptr)    */
	movq	%r9,  %r13		/* r13 = y   (element i ptr)    */
	movq	%rdi, %r14		/* r14 = rows remaining = n     */
	movq	%rdi, %rbx
	shlq	$3, %rbx		/* rbx = row stride in bytes    */
	/* rdi = n (element bound), r8 = x, xmm0 = alpha, xmm1 = beta */

.Lrow_loop:
	xorpd	%xmm4, %xmm4		/* accA <- 0.0 (dot of A row)   */
	xorpd	%xmm5, %xmm5		/* accB <- 0.0 (dot of B row)   */
	xorq	%rax, %rax		/* j = 0                        */

.Lelem_loop:
	movsd	(%r10,%rax,8), %xmm2	/* xmm2 = A[i][j]               */
	mulsd	(%r8,%rax,8),  %xmm2	/* xmm2 = A[i][j] * x[j]        */
	addsd	%xmm2, %xmm4		/* accA += ...                  */

	movsd	(%r11,%rax,8), %xmm2	/* xmm2 = B[i][j]               */
	mulsd	(%r8,%rax,8),  %xmm2	/* xmm2 = B[i][j] * x[j]        */
	addsd	%xmm2, %xmm5		/* accB += ...                  */

	incq	%rax
	cmpq	%rdi, %rax		/* while (j < n)                */
	jb	.Lelem_loop

	/*
	 * Row finish.
	 * tmp[i] must receive the raw dot product (no alpha), so store
	 * it before scaling.
	 */
	movsd	%xmm4, (%r12)		/* tmp[i] = dot(A[i], x)        */

	mulsd	%xmm0, %xmm4		/* xmm4 = alpha * dotA          */
	mulsd	%xmm1, %xmm5		/* xmm5 = beta  * dotB          */
	addsd	%xmm4, %xmm5		/* xmm5 = alpha*dotA + beta*dotB */
	movsd	%xmm5, (%r13)		/* y[i]   = ...                 */

	/* Advance to the next row / next output element */
	addq	%rbx, %r10		/* A row pointer += 8*n         */
	addq	%rbx, %r11		/* B row pointer += 8*n         */
	addq	$8, %r12		/* next tmp element             */
	addq	$8, %r13		/* next y element               */
	decq	%r14
	jnz	.Lrow_loop		/* n >= 1: at least one row is
					   always processed (do-while)  */

	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
