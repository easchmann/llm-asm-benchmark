/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   A : m x m matrix, row-major, unit lower triangular.
 *       Only the strictly-below-diagonal entries A[k][i] with k > i are used;
 *       the diagonal is implicitly 1 and everything else is ignored.
 *   B : m x n matrix, row-major, read and overwritten in place.
 *
 *   for i = 0 .. m-1:
 *     for j = 0 .. n-1:
 *       B[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 * SysV AMD64 arguments: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
 *
 * Vectorisation is over the contiguous column index j (widths 8, 4, 2, 1);
 * the k summation is strictly sequential in increasing k, exactly as written
 * in the definition, so every output element is produced in the reference
 * order.  Row i is the only row written during iteration i, while the sum
 * reads only rows k > i (which are still untouched), so the in-place update
 * is safe.  No function is called and nothing above the diagonal of A is read.
 */

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ---------- constants that never change --------------------------- */
	movq	%rdi, %r14		/* r14 = m                        */
	movq	%rsi, %r15		/* r15 = n                        */
	movq	%rdx, %r12		/* r12 = A                        */
	movq	%rcx, %r13		/* r13 = B                        */
	leaq	0(,%r15,8), %rbx	/* rbx = 8*n  : row stride of B   */
	leaq	0(,%r14,8), %r11	/* r11 = 8*m  : column stride of A*/
	vbroadcastsd %xmm0, %ymm15	/* ymm15 = (alpha,alpha,alpha,alpha) */

	/* ---------- outer loop initialisation ---------------------------- */
	movq	%r14, %rbp		/* rbp = rows still to do         */
	movq	%r13, %r8		/* r8  = &B[i][0],  i = 0         */
	movq	%r12, %r9		/* r9  = &A[i][i],  i = 0         */
	leaq	-1(%r14), %r10		/* r10 = kc = m-i-1 = m-1         */

.Lrow:
	movq	%r15, %rax		/* rax = columns still to do      */
	movq	%r8, %rdx		/* rdx = &B[i][j],  j = 0         */

	/* ============ 8 columns at a time (2 x 256 bits) ================= */
	cmpq	$8, %rax
	jl	.Ltail4

.Lcol8:
	vmovupd	(%rdx), %ymm0		/* B[i][j .. j+3]                 */
	vmovupd	32(%rdx), %ymm1		/* B[i][j+4 .. j+7]               */

	leaq	(%r9,%r11), %rdi	/* rdi = &A[i+1][i]               */
	leaq	(%rdx,%rbx), %rsi	/* rsi = &B[i+1][j]               */
	movq	%r10, %rcx		/* rcx = kc = m-i-1               */
	testq	%rcx, %rcx
	je	.Lk8end

.Lk8:
	vbroadcastsd (%rdi), %ymm2	/* a = A[k][i] in all 4 lanes     */
	vmovupd	(%rsi), %ymm3		/* B[k][j .. j+3]                 */
	vmovupd	32(%rsi), %ymm4		/* B[k][j+4 .. j+7]               */
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0	/* accumulate in increasing k     */
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	%r11, %rdi		/* next A[k][i]  (k += 1)         */
	addq	%rbx, %rsi		/* next B[k][j]  (k += 1)         */
	decq	%rcx
	jne	.Lk8

.Lk8end:
	vmulpd	%ymm15, %ymm0, %ymm0	/* * alpha                        */
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm1, 32(%rdx)
	addq	$64, %rdx		/* next column block              */
	subq	$8, %rax
	cmpq	$8, %rax
	jge	.Lcol8

	/* ============ tail: 4 columns (256 bits) ========================= */
.Ltail4:
	cmpq	$4, %rax
	jl	.Ltail2

	vmovupd	(%rdx), %ymm0
	leaq	(%r9,%r11), %rdi
	leaq	(%rdx,%rbx), %rsi
	movq	%r10, %rcx
	testq	%rcx, %rcx
	je	.Lk4end

.Lk4:
	vbroadcastsd (%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	%r11, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jne	.Lk4

.Lk4end:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)		/* writes exactly 32 bytes        */
	addq	$32, %rdx
	subq	$4, %rax

	/* ============ tail: 2 columns (128 bits) ========================= */
.Ltail2:
	cmpq	$2, %rax
	jl	.Ltail1

	vmovupd	(%rdx), %xmm0
	leaq	(%r9,%r11), %rdi
	leaq	(%rdx,%rbx), %rsi
	movq	%r10, %rcx
	testq	%rcx, %rcx
	je	.Lk2end

.Lk2:
	vmovddup (%rdi), %xmm2		/* (a, a)                         */
	vmovupd	(%rsi), %xmm3		/* two doubles of B[k][j .. j+1]  */
	vmulpd	%xmm2, %xmm3, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0
	addq	%r11, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jne	.Lk2

.Lk2end:
	vmulpd	%xmm15, %xmm0, %xmm0	/* low two lanes of xmm15 = alpha */
	vmovupd	%xmm0, (%rdx)		/* writes exactly 16 bytes        */
	addq	$16, %rdx
	subq	$2, %rax

	/* ============ tail: 1 column (scalar) =========================== */
.Ltail1:
	testq	%rax, %rax
	jle	.LrowEnd

	vmovsd	(%rdx), %xmm0
	leaq	(%r9,%r11), %rdi
	leaq	(%rdx,%rbx), %rsi
	movq	%r10, %rcx
	testq	%rcx, %rcx
	je	.Lk1end

.Lk1:
	vmovsd	(%rdi), %xmm2		/* A[k][i]                        */
	vmovsd	(%rsi), %xmm3		/* B[k][j]                        */
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	addq	%r11, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jne	.Lk1

.Lk1end:
	vmulsd	%xmm15, %xmm0, %xmm0	/* low lane of xmm15 = alpha      */
	vmovsd	%xmm0, (%rdx)		/* writes exactly 8 bytes         */

	/* ---------- next row of the outer loop -------------------------- */
.LrowEnd:
	addq	%rbx, %r8		/* &B[i+1][0]                     */
	leaq	8(%r9,%r11), %r9	/* &A[i+1][i+1] = +8*(m+1)        */
	decq	%r10			/* kc' = m-(i+1)-1 = kc-1         */
	decq	%rbp
	jne	.Lrow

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
