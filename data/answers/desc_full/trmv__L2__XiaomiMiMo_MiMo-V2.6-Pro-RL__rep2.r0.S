/*
 * trmv.S
 *
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * Computes y = L * x where L is an n x n lower triangular matrix
 * (diagonal included) stored row-major: L[i][j] lives at L[i*n + j].
 * Only entries with j <= i are used, the rest of every row is ignored.
 * x and y have n elements. y is overwrite-only, n >= 1.
 *
 * System V AMD64 ABI:  n -> %rdi,  L -> %rsi,  x -> %rdx,  y -> %rcx
 */

	.text
	.globl	trmv
	.type	trmv, @function
	.p2align 4
trmv:
	test	%rdi, %rdi
	jle	.Ldone

	xor	%r8d, %r8d		/* r8 = i  (row index) */
	mov	%rsi, %r9		/* r9 -> row i of L     */

.Lrow:
	mov	%r8, %rax
	add	$1, %rax		/* rax = m = i+1  (row length) */

	/*
	 * Accumulators:
	 *   ymm0..ymm3 : 4 x 4 doubles, main vector accumulators
	 *   ymm8       : 128-bit accumulator for the blocks of 4 leftovers
	 *   xmm10      : scalar accumulator for 1..3 leftovers
	 */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm10, %ymm10, %ymm10

	mov	%r9, %r10		/* r10 -> L row elements */
	mov	%rdx, %r11		/* r11 -> x elements     */

	cmp	$16, %rax
	jb	.Ltail

	.p2align 4
.Lloop16:
	vmovupd	(%r10), %ymm4
	vmovupd	32(%r10), %ymm5
	vmovupd	64(%r10), %ymm6
	vmovupd	96(%r10), %ymm7

	vmulpd	(%r11), %ymm4, %ymm4
	vmulpd	32(%r11), %ymm5, %ymm5
	vmulpd	64(%r11), %ymm6, %ymm6
	vmulpd	96(%r11), %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	add	$128, %r10
	add	$128, %r11
	sub	$16, %rax
	cmp	$16, %rax
	jae	.Lloop16

.Ltail:
	cmp	$8, %rax
	jb	.Ltail4

	vmovupd	(%r10), %ymm4
	vmovupd	32(%r10), %ymm5
	vmulpd	(%r11), %ymm4, %ymm4
	vmulpd	32(%r11), %ymm5, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1

	add	$64, %r10
	add	$64, %r11
	sub	$8, %rax

.Ltail4:
	cmp	$4, %rax
	jb	.Ltail1

	vmovupd	(%r10), %xmm9
	vmulpd	(%r11), %xmm9, %xmm9
	vaddpd	%xmm9, %xmm8, %xmm8

	add	$32, %r10
	add	$32, %r11
	sub	$4, %rax

.Ltail1:
	test	%rax, %rax
	jz	.Lsum

.Ltail1_loop:
	vmovsd	(%r10), %xmm9
	vmulsd	(%r11), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm10, %xmm10

	add	$8, %r10
	add	$8, %r11
	sub	$1, %rax
	jnz	.Ltail1_loop

.Lsum:
	/* Combine the four vector accumulators lane-wise. */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm8, %ymm0, %ymm0	/* ymm8 has zeros in lanes 2,3 */
	vaddpd	%ymm2, %ymm0, %ymm0

	/* Horizontal sum of the four lanes. */
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0

	/* Fold in the scalar remainder accumulator. */
	vaddsd	%xmm10, %xmm0, %xmm0

	vmovsd	%xmm0, (%rcx)

	/* Next row: y++, i++, L ptr += n*8. */
	add	$8, %rcx
	add	$1, %r8
	lea	(%r9, %rdi, 8), %r9
	cmp	%rdi, %r8
	jb	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	trmv, .-trmv

	.section	.note.GNU-stack,"",@progbits
