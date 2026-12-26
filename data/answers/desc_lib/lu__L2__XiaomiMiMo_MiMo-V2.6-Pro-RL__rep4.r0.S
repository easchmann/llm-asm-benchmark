/* lu.S -- LU factorisation with partial pivoting (row major, PA = LU)
 *
 *   long lu(long n, double *A, long *ipiv);
 *
 * Returns 0, or k+1 for the first step k whose pivot is zero.
 *
 * Register map used throughout the main loop:
 *   %rdi  n                     (kept)
 *   %rdx  ipiv                  (kept)
 *   %rbx  rowBytes = 8*n        (kept)
 *   %r11  8*n*n = size of A     (kept)
 *   %r12  k
 *   %r13  &A[k][0]
 *   %r14  &A[0][k]
 *   %r15  sing
 */

	.file	"lu.S"

	.text
	.globl	lu
	.type	lu, @function
lu:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx
	salq	$3, %rbx		/* rbx = 8*n (row stride in bytes) */
	movq	%rdi, %r11
	imulq	%rbx, %r11		/* r11 = 8*n*n (size of A) */
	xorl	%r15d, %r15d		/* sing = 0 */
	testq	%rdi, %rdi
	jle	.Ldone
	movq	%rsi, %r13		/* &A[0][0] */
	movq	%rsi, %r14		/* &A[0][0] */
	xorl	%r12d, %r12d		/* k = 0 */

	.p2align 4
.Lkloop:
	/* ---------- 1. pivot search: p = min argmax |A[i][k]| ---------- */
	leaq	(%r13,%r12,8), %rax	/* rax = &A[k][k]            */
	movq	%rax, %r10		/* r10 = address of the best  */
	movq	%r12, %r9		/* i = k                      */
	movq	%r12, %r8		/* p = k                      */
	vmovsd	(%rax), %xmm0		/* best = |A[k][k]|           */
	vandpd	.Labmask(%rip), %xmm0, %xmm0

	.p2align 4
.Lpivloop:
	incq	%r9			/* i++                       */
	addq	%rbx, %rax		/* &A[i][k]                  */
	cmpq	%rdi, %r9
	jge	.Lpivdone
	vmovsd	(%rax), %xmm1
	vandpd	.Labmask(%rip), %xmm1, %xmm1
	vucomisd %xmm0, %xmm1		/* |A[i][k]| ? best          */
	jbe	.Lpivloop		/* keep first maximum (smallest i) */
	vmovapd	%xmm1, %xmm0
	movq	%r9, %r8
	movq	%rax, %r10		/* remember &A[p][k]         */
	jmp	.Lpivloop

.Lpivdone:
	movq	%r8, (%rdx,%r12,8)	/* ipiv[k] = p               */
	vmovsd	(%r10), %xmm2		/* pivot = A[p][k]           */

	/* ---------- pivot == 0 ?  (whole subcolumn is zero) ---------- */
	vpxor	%xmm1, %xmm1, %xmm1	/* a canonical +0.0          */
	vucomisd %xmm1, %xmm2
	jp	.Lnosing		/* NaN: treat as nonzero     */
	je	.Lsing			/* +0 or -0                  */

.Lnosing:
	/* ---------- 2. interchange rows k and p ---------------------- */
	cmpq	%r8, %r12
	je	.Lswapdone
	movq	%r12, %rcx
	salq	$3, %rcx
	subq	%rcx, %r10		/* r10 = &A[p][0]            */
	movq	%rdi, %rax		/* count = n                 */
	movq	%r13, %rcx		/* rcx = &A[k][0]            */
	.p2align 4
.Lswaploop:
	cmpq	$4, %rax
	jl	.Lswaptail
	vmovupd	(%rcx), %ymm0
	vmovupd	(%r10), %ymm1
	vmovupd	%ymm1, (%rcx)
	vmovupd	%ymm0, (%r10)
	addq	$32, %rcx
	addq	$32, %r10
	subq	$4, %rax
	jmp	.Lswaploop
	.p2align 4
.Lswaptail:
	testq	%rax, %rax
	jz	.Lswapdone
	vmovsd	(%rcx), %xmm0
	vmovsd	(%r10), %xmm1
	vmovsd	%xmm1, (%rcx)
	vmovsd	%xmm0, (%r10)
	addq	$8, %rcx
	addq	$8, %r10
	decq	%rax
	jmp	.Lswaptail

.Lswapdone:
	/* ---------- 3. column k below the diagonal /= pivot ---------- */
	leaq	(%r13,%rbx), %rcx	/* &A[k+1][0]                */
	leaq	(%rcx,%r12,8), %rcx	/* &A[k+1][k]                */
	leaq	(%r14,%r11), %rax	/* &A[n][k]  (loop limit)    */
	.p2align 4
.Ldivloop:
	cmpq	%rax, %rcx
	jae	.Ldivdone
	vmovsd	(%rcx), %xmm0
	vdivsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)
	addq	%rbx, %rcx
	jmp	.Ldivloop

.Ldivdone:
	/* ---------- 4. rank-1 update (A[i][j] -= A[i][k]*A[k][j]) ------ */
	leaq	8(%r13,%r12,8), %r8	/* u   = &A[k][k+1]          */
	movq	%r8, %r10
	addq	%rbx, %r10		/* seg = &A[k+1][k+1]        */
	leaq	1(%r12), %r9		/* i = k+1                   */
	.p2align 4
.Lupdrow:
	cmpq	%rdi, %r9
	jge	.Lupddone
	vmovsd	-8(%r10), %xmm3		/* aik = A[i][k] (multiplier) */
	vbroadcastsd %xmm3, %ymm3
	movq	%rdi, %rcx
	subq	%r12, %rcx
	decq	%rcx			/* m = n-k-1 elements        */
	movq	%r10, %rax		/* pi = &A[i][k+1]           */
	movq	%r8, %rsi		/* pk = &A[k][k+1]           */
	.p2align 4
.Lupdvec:
	cmpq	$4, %rcx
	jl	.Lupdsc
	vmovupd	(%rax), %ymm0
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Lupdvec
	.p2align 4
.Lupdsc:
	testq	%rcx, %rcx
	jz	.Lupdscdone
	vmovsd	(%rax), %xmm0
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lupdsc

.Lupdscdone:
	addq	%rbx, %r10		/* next row                  */
	incq	%r9			/* i++                       */
	jmp	.Lupdrow

.Lupddone:
	jmp	.Lnextk

	/* ---------- zero pivot: remember first occurrence ------------ */
.Lsing:
	testq	%r15, %r15
	jnz	.Lnextk
	leaq	1(%r12), %r15		/* sing = k+1                */

	/* ---------- next elimination step --------------------------- */
.Lnextk:
	incq	%r12			/* k++                       */
	addq	%rbx, %r13		/* &A[k][0]                  */
	addq	$8, %r14		/* &A[0][k]                  */
	cmpq	%rdi, %r12
	jl	.Lkloop

.Ldone:
	movq	%r15, %rax
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	lu, .-lu

	.section	.rodata
	.align	16
.Labmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
