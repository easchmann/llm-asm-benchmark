/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * For each row i (ascending) and each column j:
 *   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
 *
 * A is m x m unit-lower-triangular (only k > i entries read), B is m x n,
 * both row-major, B updated in place.
 *
 * System V AMD64 args:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Register use:
 *   ymm0/xmm0  alpha (broadcast / scalar)
 *   r8   i                       r12  8*n (B row stride, bytes)
 *   r9   &B[i][0]                r13  8*m (A row stride, bytes)
 *   r10  k                       r14  8*(n & -4) (vector j-limit, bytes)
 *   r11  &A[k][i]                r15  &A[i+1][i] for current i
 *   rbx  &B[k][0]                rax  8*j (column byte offset)
 *   ymm1/xmm1 accumulator, ymm2/xmm2 A term, ymm3/xmm3 B load
 *
 * In-place safety: while writing row i only rows k > i are read; those are
 * untouched because i increases and each row is written exactly once.
 */
	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = alpha in all 4 lanes */
	leaq	(,%rsi,8), %r12			/* r12 = 8*n (B row stride) */
	leaq	(,%rdi,8), %r13			/* r13 = 8*m (A row stride) */
	movq	%rsi, %r14
	andq	$-4, %r14
	shlq	$3, %r14			/* r14 = 8*(n & -4) */
	movq	%rcx, %r9			/* r9  = &B[0][0] */
	leaq	(%rdx,%r13), %r15		/* r15 = &A[1][0] = &A[i+1][i] at i=0 */

	xorl	%r8d, %r8d			/* i = 0 */

.Louter:
	/* ---------- vector phase: columns j in blocks of 4 ---------- */
	xorl	%eax, %eax			/* rax = byte offset 8*j */
.Lvloop:
	cmpq	%r14, %rax
	jge	.Lvdone				/* while 8*j < 8*(n & -4) */
	vmovupd	(%r9,%rax), %ymm1		/* acc = B[i][j..j+3] */
	leaq	1(%r8), %r10			/* k = i+1 */
	movq	%r15, %r11			/* r11 = &A[i+1][i] */
	leaq	(%r9,%r12), %rbx		/* rbx = &B[i+1][0] */
.Lkvec:
	cmpq	%r10, %rdi
	jle	.Lkvec_done			/* while k < m */
	vbroadcastsd	(%r11), %ymm2		/* ymm2 = A[k][i] x4 */
	vmovupd	(%rbx,%rax), %ymm3		/* ymm3 = B[k][j..j+3] */
	vmulpd	%ymm3, %ymm2, %ymm2		/* A[k][i] * B[k][j..j+3] */
	vaddpd	%ymm2, %ymm1, %ymm1		/* acc += ... (ascending k) */
	addq	%r13, %r11			/* r11 = &A[k+1][i] */
	addq	%r12, %rbx			/* rbx = &B[k+1][0] */
	incq	%r10
	jmp	.Lkvec
.Lkvec_done:
	vmulpd	%ymm0, %ymm1, %ymm1		/* acc *= alpha */
	vmovupd	%ymm1, (%r9,%rax)		/* B[i][j..j+3] = acc */
	addq	$32, %rax
	jmp	.Lvloop
.Lvdone:
	/* ---------- scalar phase: remaining n & 3 columns ---------- */
.Lsloop:
	cmpq	%r12, %rax
	jge	.Lsdone				/* while 8*j < 8*n */
	vmovsd	(%r9,%rax), %xmm1		/* acc = B[i][j] */
	leaq	1(%r8), %r10			/* k = i+1 */
	movq	%r15, %r11			/* r11 = &A[i+1][i] */
	leaq	(%r9,%r12), %rbx		/* rbx = &B[i+1][0] */
.Lksc:
	cmpq	%r10, %rdi
	jle	.Lksc_done			/* while k < m */
	vmovsd	(%r11), %xmm2			/* xmm2 = A[k][i] */
	vmovsd	(%rbx,%rax), %xmm3		/* xmm3 = B[k][j] */
	vmulsd	%xmm3, %xmm2, %xmm2		/* A[k][i] * B[k][j] */
	vaddsd	%xmm2, %xmm1, %xmm1		/* acc += ... (ascending k) */
	addq	%r13, %r11			/* r11 = &A[k+1][i] */
	addq	%r12, %rbx			/* rbx = &B[k+1][0] */
	incq	%r10
	jmp	.Lksc
.Lksc_done:
	vmulsd	%xmm0, %xmm1, %xmm1		/* acc *= alpha */
	vmovsd	%xmm1, (%r9,%rax)		/* B[i][j] = acc */
	addq	$8, %rax
	jmp	.Lsloop
.Lsdone:
	addq	%r12, %r9			/* r9 = &B[i+1][0] */
	addq	%r13, %r15
	addq	$8, %r15			/* r15 += 8m+8 -> &A[i+2][i+1] */
	incq	%r8
	cmpq	%r8, %rdi
	jg	.Louter				/* while i < m */

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
