	.file	"scal.s"
	.text

	.globl	scal
	.type	scal, @function
scal:
	/*
	 * void scal(long n, double a, double *x)
	 *
	 * System V AMD64 ABI:
	 *   %rdi   = n  (number of doubles)
	 *   %xmm0  = a  (scalar multiplier)
	 *   %rsi   = x  (pointer to n doubles, updated in place)
	 *
	 * Layout of the work:
	 *   q = n >>> 2   complete groups of 4 doubles  -> AVX2 256-bit loop
	 *   r = n & 3     leftover doubles              -> SSE2 scalar loop
	 *
	 * Only volatile registers are used (%rax, %rcx, %rdi, %rsi, xmm/ymm),
	 * so nothing is pushed and no stack frame is created.  All loads and
	 * stores are unaligned ("vmovupd" / "movsd"), which is always safe here
	 * and avoids any alignment assumptions about x.
	 */

	/* ---- derive the iteration counts ------------------------------- */
	movq	%rdi, %rax		/* rax = n            */
	shrq	$2, %rax		/* rax = q = n >>> 2  */
	movq	%rdi, %rcx		/* rcx = n            */
	andq	$3, %rcx		/* rcx = r = n & 3    */

	/* ---- broadcast a into all four 64-bit lanes of %ymm3 ------------ */
	/* ymm3 = [a, a, a, a]; its low 64 bits (%xmm3) are also a, so the
	 * same register is the multiplier for the scalar tail.             */
	vbroadcastsd	%xmm0, %ymm3

	/* ---- main loop: 4 doubles per iteration ------------------------ */
	testq	%rax, %rax
	jz	.Ltail

.Lvloop:
	vmovupd	(%rsi), %ymm1		/* load x[4k .. 4k+3]      */
	vmulpd	%ymm3, %ymm1, %ymm1	/* multiply each by a      */
	vmovupd	%ymm1, (%rsi)		/* store back in place     */
	addq	$32, %rsi		/* advance 4 * 8 bytes     */
	decq	%rax
	jnz	.Lvloop

.Ltail:
	/* ---- scalar tail: 0..3 leftover doubles ------------------------ */
	testq	%rcx, %rcx
	jz	.Ldone

.Lsloop:
	movsd	(%rsi), %xmm1		/* load one double         */
	vmulsd	%xmm3, %xmm1, %xmm1	/* multiply by a           */
	movsd	%xmm1, (%rsi)		/* store back in place     */
	addq	$8, %rsi		/* advance 1 * 8 bytes     */
	decq	%rcx
	jnz	.Lsloop

.Ldone:
	vzeroupper			/* clean upper YMM state  */
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
