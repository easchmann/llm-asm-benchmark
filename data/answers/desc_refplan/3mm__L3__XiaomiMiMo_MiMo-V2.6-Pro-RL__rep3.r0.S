/*
 *  mm3(long ni, long nj, long nk, long nl, long nm,
 *      double *E, const double *A, const double *B,
 *      double *F, const double *C, const double *D, double *G)
 *
 *      E (ni x nj) = A (ni x nk) * B (nk x nj)
 *      F (nj x nl) = C (nj x nm) * D (nm x nl)
 *      G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 *  All matrices are stored row major; element (i, j) of a matrix with c
 *  columns is at index i*c + j.  E and F are used as scratch, only G is
 *  read by the caller.  Nothing but the three products above is touched.
 *
 *  Register usage of the common multiply routine (see the MMUL macro):
 *
 *      rbx  = i            row index of the output and of the left operand
 *      r13  = &X[i][0]     output row pointer
 *      r14  = &Y[i][0]     left operand row pointer
 *      r12  = &Z[0][0]     base of the right operand
 *      rbp  = k            column index of the left operand / row of Z
 *      r15  = &Z[k][0]     right operand row pointer
 *      rax  = j            column index of the output
 *      r10  = q & -4       length of the vectorised part of a row
 *      ymm0 = broadcast of Y[i][k]
 *      ymm1 / xmm1 = temporaries in the inner loop
 */

	.text

/*  MMUL X, Y, Z, P, R, Q
 *
 *  X = Y * Z where X is P x Q, Y is P x R and Z is R x Q, all row major.
 *  X is cleared first, because its contents are undefined on entry, and
 *  then every element gets its products accumulated in increasing k,
 *  exactly as a naive i-j-k triple loop would do.
 */
	.macro	MMUL X, Y, Z, P, R, Q
	movq	\X, %r13			/* r13 = output row pointer	*/
	movq	\Y, %r14			/* r14 = left operand row	*/
	movq	\Z, %r12			/* r12 = right operand base	*/
	movq	\Q, %r10
	andq	$-4, %r10			/* r10 = q & -4			*/
	xorq	%rbx, %rbx			/* i = 0			*/

.Lmm3_row\@:
	cmpq	\P, %rbx
	jge	.Lmm3_stop\@

	/* ---- zero X[i][0 .. q) ------------------------------------ */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rax, %rax
.Lmm3_zv\@:
	cmpq	%r10, %rax
	jge	.Lmm3_zvs\@
	vmovupd	%ymm0, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lmm3_zv\@
.Lmm3_zvs\@:
	cmpq	\Q, %rax
	jge	.Lmm3_zd\@
.Lmm3_zs\@:
	movq	$0, (%r13,%rax,8)
	incq	%rax
	cmpq	\Q, %rax
	jl	.Lmm3_zs\@
.Lmm3_zd\@:

	/* ---- X[i][:] += Y[i][k] * Z[k][:] for k = 0 .. r-1 --------- */
	movq	%r12, %r15			/* r15 = &Z[k][0]		*/
	xorq	%rbp, %rbp			/* k = 0			*/
.Lmm3_k\@:
	cmpq	\R, %rbp
	jge	.Lmm3_kd\@
	vbroadcastsd (%r14,%rbp,8), %ymm0	/* ymm0 = Y[i][k] broadcast	*/
	xorq	%rax, %rax
.Lmm3_jv\@:
	cmpq	%r10, %rax
	jge	.Lmm3_jvs\@
	vmovupd	(%r15,%rax,8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	(%r13,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lmm3_jv\@
.Lmm3_jvs\@:
	cmpq	\Q, %rax
	jge	.Lmm3_jd\@
.Lmm3_js\@:
	vmovsd	(%r15,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm1
	vaddsd	(%r13,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	incq	%rax
	cmpq	\Q, %rax
	jl	.Lmm3_js\@
.Lmm3_jd\@:
	leaq	(%r15,\Q,8), %r15
	incq	%rbp
	jmp	.Lmm3_k\@
.Lmm3_kd\@:

	/* ---- next row of X and of Y ------------------------------- */
	leaq	(%r13,\Q,8), %r13
	leaq	(%r14,\R,8), %r14
	incq	%rbx
	jmp	.Lmm3_row\@
.Lmm3_stop\@:
	.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	/* arguments: rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	 * stack:     8(%rsp) = A, 16 = B, 24 = F, 32 = C, 40 = D, 48 = G
	 */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* after six pushes the stack arguments sit 48 bytes higher:
	 * 56(%rsp) = A, 64 = B, 72 = F, 80 = C, 88 = D, 96 = G
	 */

	/* E (ni x nj) = A (ni x nk) * B (nk x nj)
	 * p = ni (rdi), r = nk (rdx), q = nj (rsi)
	 */
	MMUL	%r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

	/* F (nj x nl) = C (nj x nm) * D (nm x nl)
	 * p = nj (rsi), r = nm (r8), q = nl (rcx)
	 */
	MMUL	72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

	/* G (ni x nl) = E (ni x nj) * F (nj x nl)
	 * p = ni (rdi), r = nj (rsi), q = nl (rcx)
	 */
	MMUL	96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3

	.section	.note.GNU-stack,"",@progbits
