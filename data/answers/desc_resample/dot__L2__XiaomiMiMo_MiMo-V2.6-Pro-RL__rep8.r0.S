/*
 * dot.S - double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 * No calls, no stack usage, only caller-saved registers are modified.
 *
 * The products are computed with packed SIMD (AVX, 4 doubles at a time),
 * but the additions are issued one per element in strictly increasing
 * index order (s = s + x[i]*y[i]).  Floating point addition is not
 * associative, so this preserves the exact rounding sequence of a plain
 * reference loop and therefore returns a bit-identical result.
 */

	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	vxorpd	xmm0, xmm0, xmm0		/* s = 0.0 */
	xor	eax, eax			/* i = 0 */
	mov	r8, rdi				/* r8 = n */

	.p2align 4
.Lloop4:
	mov	rcx, r8
	sub	rcx, rax			/* rcx = n - i  (bytes: *8) */
	cmp	rcx, 4
	jb	.Ltail

	/* unaligned loads: x/y have no alignment guarantee */
	vmovupd	ymm1, [rsi + rax*8]		/* x[i..i+3] */
	vmovupd	ymm2, [rdx + rax*8]		/* y[i..i+3] */
	vmulpd	ymm1, ymm1, ymm2		/* p0 p1 p2 p3 */

	vextractf128 xmm2, ymm1, 1		/* xmm2 = p2 p3   */
	vaddsd	xmm0, xmm0, xmm1		/* s += p0        */
	vmovhlps xmm3, xmm1, xmm1		/* xmm3 = p1 p1   */
	vaddsd	xmm0, xmm0, xmm3		/* s += p1        */
	vaddsd	xmm0, xmm0, xmm2		/* s += p2        */
	vmovhlps xmm3, xmm2, xmm2		/* xmm3 = p3 p3   */
	vaddsd	xmm0, xmm0, xmm3		/* s += p3        */

	add	rax, 4
	jmp	.Lloop4

	.p2align 4
.Ltail:
	test	rcx, rcx
	jz	.Ldone
.Ltailloop:
	vmovsd	xmm1, [rsi + rax*8]		/* x[i] */
	vmulsd	xmm1, xmm1, [rdx + rax*8]	/* x[i] * y[i] */
	vaddsd	xmm0, xmm0, xmm1		/* s += x[i]*y[i] */
	inc	rax
	dec	rcx
	jnz	.Ltailloop

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
