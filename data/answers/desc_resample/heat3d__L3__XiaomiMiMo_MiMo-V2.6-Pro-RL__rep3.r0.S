/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * A and B are n x n x n arrays of doubles with the last index (k) fastest:
 * element (i,j,k) lives at index (i*n + j)*n + k.
 *
 * Every tstep consists of two Jacobi sweeps:
 *   1) A -> B :  B[p] = A[p] + 0.125*((A[k-1]-2A[p]+A[k+1])
 *                                  + (A[j-1]-2A[p]+A[j+1])
 *                                  + (A[i-1]-2A[p]+A[i+1]))
 *   2) B -> A :  the same with the roles of A and B exchanged.
 *
 * Only interior points (1 <= i,j,k <= n-2) are touched.  Boundaries never
 * change.  The update is simultaneous (Jacobi style) for every sweep.
 *
 * Since the k index is the fastest one, the inner-most loop runs over k with
 * fully contiguous accesses; it is vectorised with SSE2 (2 doubles/vector),
 * with a scalar cleanup for the (at most one) leftover element.
 *
 * Algebra used in the inner loop:
 *   new = p + 0.125*(sum of the 6 neighbours - 6*p)
 *       = p + 0.125*(sum6 + 2*p) - 0.125*8*p  ... i.e.
 *       = 0.125*(sum6 + 2*p)                    exactly equal to
 *         0.25*p + 0.125*sum6
 *
 * Registers
 *   r11 : remaining sweeps (2*tsteps)
 *   r12 : source array base of the current sweep
 *   r13 : destination array base of the current sweep
 *   rbx : n-2 (common trip limit of the i/j/k loops)
 *   r14 : bytes per n*n elements   (8*n*n)   -> i stride
 *   r15 : bytes per n   elements   (8*n)     -> j stride
 *   inside the sweep (all volatile):
 *     rax = i counter, rcx = j counter, rdx = k index,
 *     rsi = &src[i,j,0], rdi = &dst[i,j,0],
 *     rbp = &src[i,j-1,0], r8 = &src[i,j+1,0],
 *     r9  = &src[i-1,j,0], r10 = &src[i+1,j,0],
 *     xmm7 = 0.125 (constant)
 */

	.file	"heat3d.s"
	.text

/*
 * SWEEP SRC DST
 *   SRC/DST are register names (e.g. %r12) holding the base addresses of the
 *   source / destination arrays.  After the sweep the destination contains the
 *   updated interior values.
 */
	.macro	SWEEP	SRC	DST

	/* pointer of row (i=1, j=1): base = 1*n*n + 1*n, in bytes */
	leaq	(\SRC,%r14,1), %rsi
	addq	%r15, %rsi
	leaq	(\DST,%r14,1), %rdi
	addq	%r15, %rdi

	movq	%rbx, %rax			/* i loop counter = n-2 */
.Li\@:
	movq	%rbx, %rcx			/* j loop counter = n-2 */
.Lj\@:
	/* neighbours of the whole k-row */
	leaq	(%rsi,%r15,1), %r8		/* src[i,j+1,0] */
	movq	%rsi, %rbp
	subq	%r15, %rbp			/* src[i,j-1,0] */
	leaq	(%rsi,%r14,1), %r10		/* src[i+1,j,0] */
	movq	%rsi, %r9
	subq	%r14, %r9			/* src[i-1,j,0] */

	movq	$1, %rdx			/* k = 1 */

	/* --------- vectorised part: 2 interior points per iteration --------- */
.Lv\@:
	cmpq	%rbx, %rdx
	jge	.Ls\@				/* k >= n-2 -> scalar tail */

	movupd	(%rsi,%rdx,8), %xmm0		/* c   = A[i,j,k]   */
	movupd	-8(%rsi,%rdx,8), %xmm1		/* A[i,j,k-1]       */
	movupd	8(%rsi,%rdx,8), %xmm2		/* A[i,j,k+1]       */
	movupd	(%rbp,%rdx,8), %xmm3		/* A[i,j-1,k]       */
	movupd	(%r8,%rdx,8), %xmm4		/* A[i,j+1,k]       */
	movupd	(%r9,%rdx,8), %xmm5		/* A[i-1,j,k]       */
	movupd	(%r10,%rdx,8), %xmm6		/* A[i+1,j,k]       */

	addpd	%xmm2, %xmm1			/* second diff along k */
	addpd	%xmm4, %xmm3			/* second diff along j */
	addpd	%xmm6, %xmm5			/* second diff along i */
	addpd	%xmm3, %xmm1
	addpd	%xmm5, %xmm1			/* sum of the 6 neighbours */
	addpd	%xmm0, %xmm0			/* 2*c */
	addpd	%xmm0, %xmm1			/* sum6 + 2*c */
	mulpd	%xmm7, %xmm1			/* * 0.125 */
	movupd	%xmm1, (%rdi,%rdx,8)		/* B[i,j,k] */

	addq	$2, %rdx
	jmp	.Lv\@

	/* ----------------------- scalar tail (0/1 point) ------------------- */
.Ls\@:
	cmpq	%rbx, %rdx
	jg	.Ld\@

	movsd	(%rsi,%rdx,8), %xmm0
	movsd	-8(%rsi,%rdx,8), %xmm1
	movsd	8(%rsi,%rdx,8), %xmm2
	movsd	(%rbp,%rdx,8), %xmm3
	movsd	(%r8,%rdx,8), %xmm4
	movsd	(%r9,%rdx,8), %xmm5
	movsd	(%r10,%rdx,8), %xmm6

	addsd	%xmm2, %xmm1
	addsd	%xmm4, %xmm3
	addsd	%xmm6, %xmm5
	addsd	%xmm3, %xmm1
	addsd	%xmm5, %xmm1
	addsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm1
	mulsd	%xmm7, %xmm1
	movsd	%xmm1, (%rdi,%rdx,8)

	incq	%rdx
	jmp	.Ls\@

.Ld\@:
	/* next row: base += n (in bytes) */
	addq	%r15, %rsi
	addq	%r15, %rdi
	decq	%rcx
	jnz	.Lj\@

	/* next i plane: after the j loop the base is at i*n*n + (n-1)*n,
	   the next plane starts at (i+1)*n*n + n  -> advance by 2*n bytes */
	leaq	(%rsi,%r15,2), %rsi
	leaq	(%rdi,%r15,2), %rdi
	decq	%rax
	jnz	.Li\@

	.endm

	.p2align 4
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdx, %r12			/* A */
	movq	%rcx, %r13			/* B */

	/* strides in bytes */
	leaq	0(,%rsi,8), %r15		/* 8*n     */
	movq	%rsi, %rax
	imulq	%rsi, %rax			/* n*n     */
	leaq	0(,%rax,8), %r14		/* 8*n*n   */

	/* loop limit */
	subq	$2, %rsi
	movq	%rsi, %rbx			/* n-2 */

	/* total number of sweeps = 2*tsteps */
	leaq	(%rdi,%rdi,1), %r11

	movsd	.LC0(%rip), %xmm7		/* 0.125 */

	.p2align 4
.Lsweeps:
	SWEEP	%r12, %r13
	xchgq	%r12, %r13
	decq	%r11
	jnz	.Lsweeps

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.p2align 3
.LC0:
	.quad	0x3FC0000000000000		/* 0.125 */
