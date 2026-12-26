/* call-id: 598810
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * for i = 0 .. m-1:
 *     for j = 0 .. n-1:
 *         B[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
 *
 * Rows are updated in increasing i, and row i only reads rows k > i which are
 * still untouched, so the update can be done in place as a sequence of AXPYs
 * on row i followed by a scaling of row i by alpha.
 *
 * The accumulation order per element is exactly
 *      acc = B[i][j]; acc += A[i+1][i]*B[i+1][j]; acc += A[i+2][i]*B[i+2][j]; ...
 * (no FMA, no reassociation), so results match a naive scalar reference
 * bit-for-bit.
 */

	.text
	.globl	trmm
	.type	trmm,@function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi		/* m <= 0 ? */
	jle	.Lret
	testq	%rsi, %rsi		/* n <= 0 ? */
	jle	.Lret

	vbroadcastsd %xmm0, %ymm15	/* alpha in all lanes */

	movq	%rsi, %r9
	shlq	$3, %r9			/* r9  = n*8  (B row stride, bytes) */
	movq	%rdi, %r10
	shlq	$3, %r10		/* r10 = m*8  (A row stride, bytes) */
	movq	%r9, %rbp
	andq	$-32, %rbp		/* rbp = vectorizable byte count */

	movq	%rdi, %r8		/* r8  = rows remaining (m - i)     */
	movq	%rcx, %rbx		/* rbx = &B[i][0], i = 0            */
	leaq	(%rdx,%r10), %r14	/* r14 = &A[(i+1)*m + i], i = 0     */

/* ------------------------------------------------------------------ */
/* loop over rows i                                                   */
/* ------------------------------------------------------------------ */
.Lrow:
	movq	%r8, %r13
	decq	%r13			/* r13 = m-1-i  (number of k values) */
	movq	%r14, %r12		/* r12 = &A[(i+1)*m + i]             */
	leaq	(%rbx,%r9), %r11	/* r11 = &B[i+1][0]                  */

	cmpq	$4, %r13
	jl	.Lk1chk

/* ---------- k unrolled by 4 ---------- */
.Lk4:
	vbroadcastsd (%r12), %ymm4		/* A[k+0][i] */
	vbroadcastsd (%r12,%r10), %ymm5		/* A[k+1][i] */
	leaq	(%r12,%r10,2), %r15
	vbroadcastsd (%r15), %ymm6		/* A[k+2][i] */
	vbroadcastsd (%r15,%r10), %ymm7		/* A[k+3][i] */

	leaq	(%r11,%r9), %rdi		/* &B[k+1][0] */
	leaq	(%r11,%r9,2), %rcx		/* &B[k+2][0] */
	leaq	(%rcx,%r9), %rdx		/* &B[k+3][0] */

	xorq	%rax, %rax
	cmpq	%rbp, %rax
	jae	.Lk4tail
.Lk4v:
	vmovupd	(%rbx,%rax), %ymm1
	vmulpd	(%r11,%rax), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	(%rdi,%rax), %ymm5, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vmulpd	(%rcx,%rax), %ymm6, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmulpd	(%rdx,%rax), %ymm7, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax)
	addq	$32, %rax
	cmpq	%rbp, %rax
	jb	.Lk4v
.Lk4tail:
	cmpq	%r9, %rax
	jae	.Lk4done
.Lk4s:
	vmovsd	(%rbx,%rax), %xmm1
	vmulsd	(%r11,%rax), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	(%rdi,%rax), %xmm5, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	(%rcx,%rax), %xmm6, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	(%rdx,%rax), %xmm7, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax)
	addq	$8, %rax
	cmpq	%r9, %rax
	jb	.Lk4s
.Lk4done:
	leaq	(%r12,%r10,4), %r12	/* A ptr += 4 rows of A  */
	leaq	(%rdx,%r9), %r11	/* B ptr += 4 rows of B  */
	subq	$4, %r13
	cmpq	$4, %r13
	jge	.Lk4

/* ---------- remaining k, one at a time ---------- */
.Lk1chk:
	testq	%r13, %r13
	jle	.Lscale
.Lk1:
	vbroadcastsd (%r12), %ymm4
	xorq	%rax, %rax
	cmpq	%rbp, %rax
	jae	.Lk1tail
.Lk1v:
	vmovupd	(%rbx,%rax), %ymm1
	vmulpd	(%r11,%rax), %ymm4, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax)
	addq	$32, %rax
	cmpq	%rbp, %rax
	jb	.Lk1v
.Lk1tail:
	cmpq	%r9, %rax
	jae	.Lk1done
.Lk1s:
	vmovsd	(%rbx,%rax), %xmm1
	vmulsd	(%r11,%rax), %xmm4, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax)
	addq	$8, %rax
	cmpq	%r9, %rax
	jb	.Lk1s
.Lk1done:
	addq	%r10, %r12
	addq	%r9, %r11
	decq	%r13
	jnz	.Lk1

/* ---------- scale row i by alpha ---------- */
.Lscale:
	xorq	%rax, %rax
	cmpq	%rbp, %rax
	jae	.Lsctail
.Lscv:
	vmulpd	(%rbx,%rax), %ymm15, %ymm1
	vmovupd	%ymm1, (%rbx,%rax)
	addq	$32, %rax
	cmpq	%rbp, %rax
	jb	.Lscv
.Lsctail:
	cmpq	%r9, %rax
	jae	.Lscdone
.Lscs:
	vmulsd	(%rbx,%rax), %xmm15, %xmm1
	vmovsd	%xmm1, (%rbx,%rax)
	addq	$8, %rax
	cmpq	%r9, %rax
	jb	.Lscs
.Lscdone:
	addq	%r9, %rbx		/* next row of B            */
	addq	%r10, %r14		/* &A[(i+2)*m + (i+1)]      */
	addq	$8, %r14
	decq	%r8
	jnz	.Lrow

.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
