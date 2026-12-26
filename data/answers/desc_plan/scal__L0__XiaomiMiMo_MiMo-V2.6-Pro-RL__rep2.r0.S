/* scal(n, a, x): for (i = 0; i < n; i++) x[i] = a * x[i];
 *
 * System V AMD64 ABI:  n in %rdi,  a in %xmm0 (low 64 bits),  x in %rsi.
 *
 * Partition n = 4*q + r (q = n >> 2, r = n & 3):
 *   - q  groups of 4 doubles processed with 256-bit AVX (32 bytes/iter),
 *   - up to 2 remaining doubles with 128-bit AVX,
 *   - up to 1 remaining double with scalar AVX.
 * All word-sized accesses are exactly sized, so no access ever goes past
 * x[8*n - 1].  Unaligned loads/stores are used on purpose (x need only be
 * 8-byte aligned).  Only caller-saved registers are used; no stack frame,
 * no prologue/epilogue saves, no calls.
 */

	.text
	.globl scal
	.type scal, @function
	.p2align 4
scal:
	/* --- derive counts from n while it is still intact ---------------- */
	movq	%rdi, %rcx		/* %rcx = n                        */
	shrq	$2, %rcx		/* %rcx = q = n >> 2               */
	andl	$3, %edi		/* %edi = r = n & 3 (0..3)         */

	/* --- broadcast a into 4 lanes: ymm0 = [a,a,a,a] ------------------ */
	vmovddup	%xmm0, %xmm0		/* xmm0 = [a,a]  (AVX, reads only
						   the defined low 64 bits)      */
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	/* ymm0 = [a,a,a,a]             */

	/* --- main loop: q iterations of 4 doubles ----------------------- */
	testq	%rcx, %rcx
	jz	.Ltail			/* nothing to vectorize            */
	.p2align 4
.Lloop:
	vmovupd	(%rsi), %ymm1		/* load  x[4k .. 4k+3]             */
	vmulpd	%ymm0, %ymm1, %ymm1	/* multiply by a                   */
	vmovupd	%ymm1, (%rsi)		/* store back in place             */
	addq	$32, %rsi		/* advance 4 doubles               */
	decq	%rcx
	jnz	.Lloop

	/* --- tail: exactly the remaining r elements ---------------------- */
.Ltail:
	testl	$2, %edi		/* r & 2 ? -> 2-wide step          */
	jz	.Lodd
	vmovupd	(%rsi), %xmm1		/* load 2 doubles                  */
	vmulpd	%xmm0, %xmm1, %xmm1	/* low 128 bits of xmm0 = [a,a]    */
	vmovupd	%xmm1, (%rsi)		/* store 2 doubles                 */
	addq	$16, %rsi

.Lodd:
	testl	$1, %edi		/* r & 1 ? -> scalar step          */
	jz	.Ldone
	vmovsd	(%rsi), %xmm1		/* load one double                 */
	vmulsd	%xmm0, %xmm1, %xmm1	/* low 64 bits of xmm0 = a         */
	vmovsd	%xmm1, (%rsi)		/* store one double                */

.Ldone:
	vzeroupper			/* clean upper halves for SSE callers */
	ret
	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
