/*
 * jacobi1d.S -- x86-64 (System V, GNU as, AT&T syntax)
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Repeat tsteps times:
 *   for i = 1..n-2 : B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i = 1..n-2 : A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * One C step = two structurally identical "sweeps", each of which computes
 *   dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0   for i = 1..n-2
 * with (src,dst) = (A,B) then (B,A).  The sweep body is written once and
 * the two base pointers are exchanged between the two sweeps of a step.
 *
 * Per sweep:  m = n-2 interior elements are stored to dst[1 .. n-2];
 * the sliding window loads are
 *     L0 = src[4k .. 4k+3]   (i-1)
 *     L1 = src[4k+1 .. 4k+4] (i)
 *     L2 = src[4k+2 .. 4k+5] (i+1)
 * so the highest source element ever read is src[4*nv+1] <= src[n-1]
 * (vector part) and src[n-1] (tail part); dst[0] and dst[n-1] are never
 * written.  Additions and the division follow the C order/exact division
 * so results are bit-identical to the reference semantics.
 *
 * No external call is made; %rbx/%r12/%r13 are the only callee-saved
 * registers used and are saved/restored.  All memory accesses are
 * unaligned; no alignment of A/B is assumed.  AVX (256-bit packed double)
 * is used; no AVX-512.
 */

	.file	"jacobi1d.S"
	.text
	.p2align 4
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	/* --- degenerate inputs: nothing may be written --- */
	cmpq	$3, %rsi		/* n < 3 ? -> no interior points */
	jl	.Lexit
	testq	%rdi, %rdi		/* tsteps < 1 ? -> nothing to do */
	jle	.Lexit

	/* --- sweep geometry --- */
	leaq	-2(%rsi), %r10		/* m  = n-2                       */
	movq	%r10, %r12
	shrq	$2, %r12		/* nv = m >> 2  (vector iterations) */
	andq	$3, %r10		/* rs = m & 3   (scalar tail count)  */
	movq	%r10, %r13

	movq	%rdx, %r8		/* %r8 = src base (starts as A)     */
	movq	%rcx, %r9		/* %r9 = dst base (starts as B)     */
	movq	%rdi, %rbx		/* %rbx = remaining steps           */

	/* --- constants: 3.0 as packed vector and as scalar --- */
	vbroadcastsd	.LC3(%rip), %ymm3
	vmovsd	.LC3(%rip), %xmm5

	.p2align 4
.Lstep:
	movq	$2, %r10		/* two sweeps per step (A->B, B->A) */

	.p2align 4
.Lsweep:
	movq	%r8, %rsi		/* p_s = src + 0        */
	leaq	8(%r9), %rdi		/* p_d = dst + 1 double */

	/* ---- vector loop: 4 doubles per iteration ---- */
	movq	%r12, %rcx
	testq	%rcx, %rcx
	je	.Ltail
	.p2align 4
.Lvec:
	vmovupd	(%rsi), %ymm0		/* src[i-1] , i = 4k+1..4k+4 */
	vmovupd	8(%rsi), %ymm1		/* src[i]                    */
	vmovupd	16(%rsi), %ymm2		/* src[i+1]                  */
	vaddpd	%ymm1, %ymm0, %ymm0	/* (a + b)                   */
	vaddpd	%ymm2, %ymm0, %ymm0	/* ((a + b) + c)             */
	vdivpd	%ymm3, %ymm0, %ymm0	/* / 3.0 (exact division)    */
	vmovupd	%ymm0, (%rdi)		/* dst[4k+1 .. 4k+4]         */
	addq	$32, %rsi
	addq	$32, %rdi
	decq	%rcx
	jnz	.Lvec

	/* ---- scalar tail: rs = (n-2) & 3 elements ---- */
.Ltail:
	movq	%r13, %rcx
	testq	%rcx, %rcx
	je	.Lswap
	.p2align 4
.Ltail_loop:
	vmovsd	(%rsi), %xmm0		/* src[i-1] */
	vmovsd	8(%rsi), %xmm1		/* src[i]   */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	16(%rsi), %xmm1		/* src[i+1] */
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm5, %xmm0, %xmm0	/* / 3.0    */
	vmovsd	%xmm0, (%rdi)		/* dst[i]   */
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jnz	.Ltail_loop

	/* ---- exchange src/dst and finish the sweep ---- */
.Lswap:
	movq	%r8, %rax
	movq	%r9, %r8
	movq	%rax, %r9
	decq	%r10
	jnz	.Lsweep

	decq	%rbx
	jnz	.Lstep

.Lexit:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.p2align 3
.LC3:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
