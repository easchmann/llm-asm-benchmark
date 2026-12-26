/* scal(long n, double a, double *x)
 * x86-64, GNU assembler, AT&T syntax, System V AMD64 ABI (Linux)
 *
 * %rdi = n, %xmm0 = a, %rsi = x
 * Multiplies each of the n doubles in x[] by a, in place.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	/* ---- setup ------------------------------------------------------- */
	movq	%rdi, %rcx
	andq	$3, %rcx			/* %rcx = r = n & 3 (tail count) */
	movq	%rdi, %rax
	subq	%rcx, %rax			/* %rax = n4 = n - r (multiple of 4) */
	leaq	(%rsi, %rax, 8), %r8		/* %r8 = x + 8*n4 (vector loop end) */
	vbroadcastsd	%xmm0, %ymm0		/* %ymm0 = [a a a a]; %xmm0 still = a */

	testq	%rax, %rax
	jz	.Ltail				/* n < 4: skip vector loop entirely */

	/* ---- vector loop: 4 doubles per iteration, 32-byte stride -------- */
.Lvloop:
	vmovupd	(%rsi), %ymm1			/* load 4 doubles */
	vmulpd	%ymm0, %ymm1, %ymm1		/* scale by a */
	vmovupd	%ymm1, (%rsi)			/* store back in place */
	addq	$32, %rsi
	cmpq	%r8, %rsi
	jb	.Lvloop

	/* ---- scalar tail: 0..3 remaining elements, 8-byte stride --------- */
.Ltail:
	testq	%rcx, %rcx
	jz	.Ldone

.Lsloop:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lsloop

	/* ---- epilogue --------------------------------------------------- */
.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
