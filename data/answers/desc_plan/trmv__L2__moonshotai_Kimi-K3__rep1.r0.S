/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L x, L is n x n lower triangular (row-major, only j <= i valid).
 *
 * System V AMD64:
 *   %rdi = n, %rsi = L, %rdx = x, %rcx = y
 *
 * Strategy: per-row dot product over the i+1 contiguous valid elements.
 * Four 256-bit accumulators, unrolled by 4 vectors (16 doubles), then a
 * single-vector loop, horizontal reduction, then a scalar tail.
 * Only caller-saved registers are used; no stack frame.
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	lea	(,%rdi,8), %r11		# %r11 = row stride of L in bytes = 8*n
	mov	$8, %r8			# %r8 = B = valid bytes in current row = 8*(i+1)

	/* n >= 1 is guaranteed, so enter the row loop directly */
.Lrow:
	/* %rsi points at L row i; zero the four accumulators */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xor	%r9, %r9		# %r9 = 8*j, byte offset into row and x

	/* Loop A: 16 doubles (128 bytes) per iteration */
	mov	%r8, %r10
	and	$-128, %r10		# limit = B rounded down to multiple of 128
.Lvec4:
	cmp	%r10, %r9
	jae	.Lvec4_done
	vmovupd	(%rdx,%r9), %ymm4
	vmulpd	(%rsi,%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rdx,%r9), %ymm4
	vmulpd	32(%rsi,%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1
	vmovupd	64(%rdx,%r9), %ymm4
	vmulpd	64(%rsi,%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	96(%rdx,%r9), %ymm4
	vmulpd	96(%rsi,%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	add	$128, %r9
	jmp	.Lvec4
.Lvec4_done:

	/* Loop B: 4 doubles (32 bytes) per iteration, runs 0-3 times */
	mov	%r8, %r10
	and	$-32, %r10		# limit = B rounded down to multiple of 32
.Lvec1:
	cmp	%r10, %r9
	jae	.Lvec1_done
	vmovupd	(%rdx,%r9), %ymm4
	vmulpd	(%rsi,%r9), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	add	$32, %r9
	jmp	.Lvec1
.Lvec1_done:

	/* Horizontal reduction of ymm0..ymm3 into low double of %xmm0 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* Scalar tail: remaining 0-3 valid elements (j <= i) */
.Ltail:
	cmp	%r8, %r9
	jae	.Ltail_done
	vmovsd	(%rsi,%r9), %xmm1
	vmulsd	(%rdx,%r9), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %r9
	jmp	.Ltail
.Ltail_done:

	vmovsd	%xmm0, (%rcx)		# y[i] = dot product of row i

	add	%r11, %rsi		# advance to next row of L (skips upper garbage)
	add	$8, %rcx		# advance to y[i+1]
	add	$8, %r8			# next row has one more valid element
	sub	$1, %rdi
	jnz	.Lrow

	vzeroupper
	ret
	.size	trmv, .-trmv

	.section .note.GNU-stack,"",@progbits
