/* ---------------------------------------------------------------------------
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64: n in %rdi, a in %rsi, counts in %rdx.
 * No calls, no stack frame, no callee-saved registers touched.
 *
 * Algorithm: the classic SWAR 64-bit population count, driven over whole
 * vectors at a time (4 words per ymm, 2 / 1 word in the tail):
 *
 *     u = x - ((x >> 1) & 0x5555555555555555)
 *     u = (u & 0x3333333333333333) + ((u >> 2) & 0x3333333333333333)
 *     u = (u + (u >> 4)) & 0x0F0F0F0F0F0F0F0F   (each byte now holds 0..8)
 *     cnt = sum of the 8 bytes of u  ->  done with vpsadbw against zero, which
 *           places the 16-bit sum in the low word of each 64-bit lane and
 *           zeroes the rest of the lane, so the result can be stored directly
 *           as a long (counts[] = 0..64).
 *
 * Note: all memory operations use the unaligned-tolerant encodings, so no
 * alignment assumption is made; all widths match exactly the number of
 * elements still owed, so nothing is read or written outside a[] / counts[].
 * ------------------------------------------------------------------------- */

	.macro	PCPOPCNT	v, t, s, z	/* v: data, t/s: scratch, z: zero reg */
	vpsrlq	$1, \v, \t
	vpand	K55(%rip), \t, \t
	vpsubq	\t, \v, \v
	vpand	K33(%rip), \v, \t
	vpsrlq	$2, \v, \s
	vpand	K33(%rip), \s, \s
	vpaddq	\s, \t, \v
	vpsrlq	$4, \v, \t
	vpaddq	\t, \v, \v
	vpand	K0F(%rip), \v, \v
	vpsadbw	\z, \v, \v		/* byte sums -> low 16 bits of each qword */
	.endm

	.text
	.p2align 4
	.globl	popcount
	.type	popcount, @function
popcount:
	testq	%rdi, %rdi
	jle	.Ldone			/* defensive: nothing to do for n <= 0 */

	movq	%rdi, %rcx
	shrq	$3, %rcx		/* rcx = n / 8 (8-word blocks)  */
	movq	%rdi, %rax
	andq	$7, %rax		/* rax = n % 8 (remainder 0..7) */

	vpxor	%ymm3, %ymm3, %ymm3	/* ymm3 = all zeroes            */

	testq	%rcx, %rcx
	je	.Lrest			/* fewer than 8 words overall   */

	.p2align 4
.Lloop:					/* 8 words per iteration        */
	vmovdqu	(%rsi), %ymm0
	vmovdqu	32(%rsi), %ymm4
	PCPOPCNT %ymm0, %ymm1, %ymm2, %ymm3
	PCPOPCNT %ymm4, %ymm5, %ymm6, %ymm3
	vmovdqu	%ymm0, (%rdx)
	vmovdqu	%ymm4, 32(%rdx)
	addq	$64, %rsi
	addq	$64, %rdx
	decq	%rcx
	jne	.Lloop

.Lrest:
	testb	$4, %al
	jz	.Lrest2
	vmovdqu	(%rsi), %ymm0		/* 4 remaining words */
	PCPOPCNT %ymm0, %ymm1, %ymm2, %ymm3
	vmovdqu	%ymm0, (%rdx)
	addq	$32, %rsi
	addq	$32, %rdx

.Lrest2:
	testb	$2, %al
	jz	.Lrest1
	vmovdqu	(%rsi), %xmm0		/* 2 remaining words */
	PCPOPCNT %xmm0, %xmm1, %xmm2, %xmm3
	vmovdqu	%xmm0, (%rdx)
	addq	$16, %rsi
	addq	$16, %rdx

.Lrest1:
	testb	$1, %al
	jz	.Ldone
	vmovq	(%rsi), %xmm0		/* 1 remaining word: 8-byte load/store */
	PCPOPCNT %xmm0, %xmm1, %xmm2, %xmm3
	vmovq	%xmm0, (%rdx)

.Ldone:
	vzeroupper
	ret
	.size	popcount, .-popcount

	.section	.rodata
	.balign	32
K55:	.quad	0x5555555555555555, 0x5555555555555555
	.quad	0x5555555555555555, 0x5555555555555555
	.balign	32
K33:	.quad	0x3333333333333333, 0x3333333333333333
	.quad	0x3333333333333333, 0x3333333333333333
	.balign	32
K0F:	.quad	0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
	.quad	0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

	.section	.note.GNU-stack,"",@progbits
