/*
 * void scal(long n, double a, double *x);
 *
 * x[i] = a * x[i],  i = 0 .. n-1   (in place)
 *
 * System V AMD64 ABI:
 *   rdi = n   (long, element count, n >= 1)
 *   xmm0 = a  (double scalar)
 *   rsi = x   (pointer to n doubles, 8 bytes per element)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux.  Uses AVX2 (256-bit) for the
 * bulk loop and its 4-element tail, SSE2 (128-bit) and scalar SSE for the
 * 2- and 1-element tails.  All loads/stores are unaligned forms, so x needs
 * no particular alignment.  No AVX-512, no function calls, no stack frame,
 * no callee-saved registers touched.
 *
 * Tail decomposition: n = 8*(n>>3) + (n&4) + (n&2) + (n&1) covers exactly
 * the indices [0, n) once each, no element skipped, no overrun.
 */

	.section .note.GNU-stack,"",@progbits

	.text
	.globl scal
	.type scal, @function
scal:
	/* rdi = n,  xmm0 = a,  rsi = x (advanced while processing) */

	/* ymm1 = (a, a, a, a); xmm1 = (a, a) = low half of ymm1
	   (used for the 128-bit and scalar tails) */
	vbroadcastsd	%xmm0, %ymm1

	/* ---- block loop: 8 elements (64 bytes) per iteration ---- */
	movq		%rdi, %rcx
	shrq		$3, %rcx		/* rcx = n >> 3 = number of 8-elem blocks */
	jz		.Ltails			/* n < 8: skip loop (also covers n == 0) */

.Lloop:
	vmovupd		(%rsi), %ymm2		/* elements 8k .. 8k+3 */
	vmovupd		32(%rsi), %ymm3		/* elements 8k+4 .. 8k+7 */
	vmulpd		%ymm1, %ymm2, %ymm2
	vmulpd		%ymm1, %ymm3, %ymm3
	vmovupd		%ymm2, (%rsi)
	vmovupd		%ymm3, 32(%rsi)
	addq		$64, %rsi		/* advance 8 doubles */
	decq		%rcx
	jnz		.Lloop

.Ltails:
	/* ---- tail of 4 elements (32 bytes) iff (n & 4) != 0 ---- */
	testq		$4, %rdi
	jz		.Ltail2
	vmovupd		(%rsi), %ymm2
	vmulpd		%ymm1, %ymm2, %ymm2
	vmovupd		%ymm2, (%rsi)
	addq		$32, %rsi

.Ltail2:
	/* ---- tail of 2 elements (16 bytes) iff (n & 2) != 0 ---- */
	testq		$2, %rdi
	jz		.Ltail1
	vmovupd		(%rsi), %xmm2
	vmulpd		%xmm1, %xmm2, %xmm2
	vmovupd		%xmm2, (%rsi)
	addq		$16, %rsi

.Ltail1:
	/* ---- tail of 1 element (8 bytes) iff (n & 1) != 0 ---- */
	testq		$1, %rdi
	jz		.Ldone
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm1, %xmm2, %xmm2
	vmovsd		%xmm2, (%rsi)

.Ldone:
	vzeroupper
	ret

	.size scal, .-scal
