	.file	"lu.S"

/*
 *  long lu(long n, double *A, long *ipiv);
 *
 *  In-place LU factorization with partial row pivoting:
 *
 *    info = 0
 *    for (k = 0; k < n; ++k) {
 *        p = smallest i >= k maximizing |A[i][k]|
 *        ipiv[k] = p
 *        if (A[p][k] != 0.0) {
 *            swap rows k and p of A (all n columns)
 *            for (i = k+1; i < n; ++i) A[i][k] /= A[k][k]
 *        } else if (info == 0) {
 *            info = k + 1
 *        }
 *        for (i = k+1; i < n; ++i)
 *            for (j = k+1; j < n; ++j)
 *                A[i][j] -= A[i][k] * A[k][j]
 *    }
 *    return info
 *
 *  A is n x n, row major: element (i,j) is at A[i*n + j].
 *  x86-64, System V ABI, GNU assembler, AT&T syntax.
 *  Uses only SSE2/AVX encodings (no AVX-512), makes no calls.
 */

	.text
	.globl	lu
	.type	lu, @function
	.p2align	4
lu:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n */
	leaq	(,%rdi,8), %rbp		/* rbp = 8*n = row stride in bytes */
	movq	%rsi, %r13		/* r13 = &A[k][k] */
	movq	%rdx, %r14		/* r14 = ipiv */
	xorl	%r15d, %r15d		/* r15 = info = 0 */
	xorl	%ebx, %ebx		/* rbx = k = 0 */

	movabsq	$0x7fffffffffffffff, %rax
	vmovq	%rax, %xmm8		/* mask that drops the sign bit */
	vxorpd	%ymm9, %ymm9, %ymm9	/* zero */

.Lk_loop:
	cmpq	%r12, %rbx
	jge	.Lk_end

	/* --- 1) pivot search: p = smallest i >= k with max |A[i][k]| --- */
	vmovsd	(%r13), %xmm0		/* best = |A[k][k]| */
	vandpd	%xmm8, %xmm0, %xmm0
	movq	%rbx, %rcx		/* p = k */
	leaq	1(%rbx), %rsi		/* i = k+1 */
	leaq	(%r13,%rbp), %rdx	/* rdx = &A[i][k] */
.Lpiv_loop:
	cmpq	%r12, %rsi
	jge	.Lpiv_done
	vmovsd	(%rdx), %xmm1
	vandpd	%xmm8, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1		/* candidate ? best */
	jbe	.Lpiv_next		/* replace only on strictly greater */
	movq	%rsi, %rcx
	vmovapd	%xmm1, %xmm0
.Lpiv_next:
	addq	%rbp, %rdx
	incq	%rsi
	jmp	.Lpiv_loop
.Lpiv_done:
	movq	%rcx, (%r14,%rbx,8)	/* ipiv[k] = p */

	/* --- 2) test A[p][k] --- */
	movq	%rcx, %rdx
	subq	%rbx, %rdx
	imulq	%rbp, %rdx
	leaq	(%r13,%rdx), %rdx	/* rdx = &A[p][k] */
	vmovsd	(%rdx), %xmm1
	vucomisd %xmm9, %xmm1		/* A[p][k] ? 0.0 */
	jp	.Lnonzero		/* NaN counts as nonzero */
	je	.Lzero

.Lnonzero:
	/* --- 3) swap rows k and p, all n columns --- */
	cmpq	%rcx, %rbx
	je	.Lswap_done
	leaq	(,%rbx,8), %rax
	movq	%r13, %rsi
	subq	%rax, %rsi		/* rsi = &A[k][0] */
	movq	%rdx, %rdi
	subq	%rax, %rdi		/* rdi = &A[p][0] */
	movq	%r12, %r8		/* r8 = n */
.Lswap4:
	cmpq	$4, %r8
	jl	.Lswap_tail
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdi), %ymm2
	vmovupd	%ymm2, (%rsi)
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %r8
	jmp	.Lswap4
.Lswap_tail:
	cmpq	$2, %r8
	jl	.Lswap1
	vmovupd	(%rsi), %xmm1
	vmovupd	(%rdi), %xmm2
	vmovupd	%xmm2, (%rsi)
	vmovupd	%xmm1, (%rdi)
	addq	$16, %rsi
	addq	$16, %rdi
	subq	$2, %r8
.Lswap1:
	testq	%r8, %r8
	jz	.Lswap_done
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdi), %xmm2
	vmovsd	%xmm2, (%rsi)
	vmovsd	%xmm1, (%rdi)
.Lswap_done:

	/* --- 4) A[i][k] = A[i][k] / A[k][k],  i = k+1 .. n-1 --- */
	vmovsd	(%r13), %xmm1		/* A[k][k] after the swap */
	leaq	1(%rbx), %rsi
	leaq	(%r13,%rbp), %rdx
.Lscale_loop:
	cmpq	%r12, %rsi
	jge	.Lupdate
	vmovsd	(%rdx), %xmm2
	vdivsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	%rbp, %rdx
	incq	%rsi
	jmp	.Lscale_loop

.Lzero:
	testq	%r15, %r15
	jne	.Lupdate
	leaq	1(%rbx), %r15		/* info = k+1 */

	/* --- 5) A[i][j] -= A[i][k] * A[k][j],  i,j = k+1 .. n-1 --- */
.Lupdate:
	movq	%r12, %r8
	decq	%r8
	subq	%rbx, %r8		/* r8 = n-1-k  (inner length) */
	je	.Lcont
	leaq	1(%rbx), %rsi		/* i = k+1 */
	leaq	(%r13,%rbp), %rdx	/* rdx = &A[i][k] */
.Lrow_loop:
	cmpq	%r12, %rsi
	jge	.Lcont
	vbroadcastsd (%rdx), %ymm0	/* ymm0 = A[i][k] x 4 */
	leaq	8(%rdx), %r9		/* r9  = &A[i][k+1] */
	leaq	8(%r13), %r10		/* r10 = &A[k][k+1] */
	movq	%r8, %r11

.Lvec8:
	cmpq	$8, %r11
	jl	.Lvec4
	vmovupd	(%r10), %ymm1
	vmovupd	32(%r10), %ymm3
	vmovupd	(%r9), %ymm2
	vmovupd	32(%r9), %ymm4
	vmulpd	%ymm1, %ymm0, %ymm1
	vmulpd	%ymm3, %ymm0, %ymm3
	vsubpd	%ymm1, %ymm2, %ymm2
	vsubpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm2, (%r9)
	vmovupd	%ymm4, 32(%r9)
	addq	$64, %r9
	addq	$64, %r10
	subq	$8, %r11
	jmp	.Lvec8

.Lvec4:
	cmpq	$4, %r11
	jl	.Lvec2
	vmovupd	(%r10), %ymm1
	vmovupd	(%r9), %ymm2
	vmulpd	%ymm1, %ymm0, %ymm1
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r9)
	addq	$32, %r9
	addq	$32, %r10
	subq	$4, %r11

.Lvec2:
	cmpq	$2, %r11
	jl	.Lvec1
	vmovupd	(%r10), %xmm1
	vmovupd	(%r9), %xmm2
	vmulpd	%xmm1, %xmm0, %xmm1
	vsubpd	%xmm1, %xmm2, %xmm2
	vmovupd	%xmm2, (%r9)
	addq	$16, %r9
	addq	$16, %r10
	subq	$2, %r11

.Lvec1:
	testq	%r11, %r11
	jz	.Lrow_next
	vmovsd	(%r10), %xmm1
	vmovsd	(%r9), %xmm2
	vmulsd	%xmm1, %xmm0, %xmm1
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r9)

.Lrow_next:
	addq	%rbp, %rdx		/* &A[i+1][k] */
	incq	%rsi
	jmp	.Lrow_loop

.Lcont:
	incq	%rbx
	addq	%rbp, %r13
	addq	$8, %r13		/* r13 = &A[k+1][k+1] */
	jmp	.Lk_loop

.Lk_end:
	movq	%r15, %rax		/* return info */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	lu, .-lu

	.section	.note.GNU-stack,"",@progbits
