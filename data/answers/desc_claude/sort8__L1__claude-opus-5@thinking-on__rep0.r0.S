/* sort8: sort each group of 8 consecutive longs in ascending order.
 *
 *   void sort8(long n, long *a)      n = rdi (positive multiple of 8), a = rsi
 *
 * Strategy:
 *   The main loop handles 4 groups (32 longs) at a time.  The 4x8 block is
 *   transposed (two 4x4 qword transposes) so that register ymmK holds
 *   element K of each of the 4 groups.  A 19-comparator Batcher odd-even
 *   merge sorting network is then run with vpcmpgtq + vpblendvb (branch-free,
 *   4 groups in parallel), and the result is transposed back and stored.
 *   Leftover groups (0..3) are handled by the same network in scalar
 *   registers with cmov.
 */

	.text

/* ---- scalar compare-exchange: \a = min(\a,\b), \b = max(\a,\b) ---- */
.macro	SCMP a, b
	mov	\a, %rbp
	cmp	\b, \a
	cmovg	\b, \a			/* \a = min */
	cmovg	%rbp, \b		/* \b = max */
.endm

/* ---- vector compare-exchange on signed 64-bit lanes ---- */
.macro	VCMP A, B
	vpcmpgtq \B, \A, %ymm8		/* ymm8 = (A > B) ? ~0 : 0   */
	vpblendvb %ymm8, \B, \A, %ymm9	/* ymm9 = mask ? B : A = min */
	vpblendvb %ymm8, \A, \B, \B	/* B    = mask ? A : B = max */
	vmovdqa	%ymm9, \A
.endm

/* ---- 4x4 transpose of 64-bit elements (its own inverse) ----
 * in : r0..r3 = rows        out: r0..r3 = columns
 * clobbers ymm10..ymm13
 */
.macro	TRANS4 r0, r1, r2, r3
	vunpcklpd \r1, \r0, %ymm10
	vunpckhpd \r1, \r0, %ymm11
	vunpcklpd \r3, \r2, %ymm12
	vunpckhpd \r3, \r2, %ymm13
	vperm2f128 $0x20, %ymm12, %ymm10, \r0
	vperm2f128 $0x20, %ymm13, %ymm11, \r1
	vperm2f128 $0x31, %ymm12, %ymm10, \r2
	vperm2f128 $0x31, %ymm13, %ymm11, \r3
.endm

	.globl	sort8
	.type	sort8, @function
	.p2align 4
sort8:
	push	%rbx
	push	%rbp

	shr	$3, %rdi		/* rdi = number of 8-element groups */
	je	.Lret
	cmp	$4, %rdi
	jb	.Lscalar

	.p2align 4
.Lvloop:
	/* ---- load elements 0..3 of the 4 groups and transpose ---- */
	vmovdqu	0(%rsi), %ymm0
	vmovdqu	64(%rsi), %ymm1
	vmovdqu	128(%rsi), %ymm2
	vmovdqu	192(%rsi), %ymm3
	TRANS4	%ymm0, %ymm1, %ymm2, %ymm3

	/* ---- load elements 4..7 of the 4 groups and transpose ---- */
	vmovdqu	32(%rsi), %ymm4
	vmovdqu	96(%rsi), %ymm5
	vmovdqu	160(%rsi), %ymm6
	vmovdqu	224(%rsi), %ymm7
	TRANS4	%ymm4, %ymm5, %ymm6, %ymm7

	/* ---- 19-comparator sorting network, depth 6 ---- */
	VCMP	%ymm0, %ymm1
	VCMP	%ymm2, %ymm3
	VCMP	%ymm4, %ymm5
	VCMP	%ymm6, %ymm7

	VCMP	%ymm0, %ymm2
	VCMP	%ymm1, %ymm3
	VCMP	%ymm4, %ymm6
	VCMP	%ymm5, %ymm7

	VCMP	%ymm1, %ymm2
	VCMP	%ymm5, %ymm6

	VCMP	%ymm0, %ymm4
	VCMP	%ymm1, %ymm5
	VCMP	%ymm2, %ymm6
	VCMP	%ymm3, %ymm7

	VCMP	%ymm2, %ymm4
	VCMP	%ymm3, %ymm5

	VCMP	%ymm1, %ymm2
	VCMP	%ymm3, %ymm4
	VCMP	%ymm5, %ymm6

	/* ---- transpose back and store ---- */
	TRANS4	%ymm0, %ymm1, %ymm2, %ymm3
	vmovdqu	%ymm0, 0(%rsi)
	vmovdqu	%ymm1, 64(%rsi)
	vmovdqu	%ymm2, 128(%rsi)
	vmovdqu	%ymm3, 192(%rsi)

	TRANS4	%ymm4, %ymm5, %ymm6, %ymm7
	vmovdqu	%ymm4, 32(%rsi)
	vmovdqu	%ymm5, 96(%rsi)
	vmovdqu	%ymm6, 160(%rsi)
	vmovdqu	%ymm7, 224(%rsi)

	add	$256, %rsi
	sub	$4, %rdi
	cmp	$4, %rdi
	jae	.Lvloop

	vzeroupper
	test	%rdi, %rdi
	je	.Lret

	/* ---- scalar tail: 1..3 remaining groups ---- */
	.p2align 4
.Lscalar:
.Lscloop:
	mov	0(%rsi), %rax
	mov	8(%rsi), %rcx
	mov	16(%rsi), %rdx
	mov	24(%rsi), %r8
	mov	32(%rsi), %r9
	mov	40(%rsi), %r10
	mov	48(%rsi), %r11
	mov	56(%rsi), %rbx

	SCMP	%rax, %rcx
	SCMP	%rdx, %r8
	SCMP	%r9, %r10
	SCMP	%r11, %rbx

	SCMP	%rax, %rdx
	SCMP	%rcx, %r8
	SCMP	%r9, %r11
	SCMP	%r10, %rbx

	SCMP	%rcx, %rdx
	SCMP	%r10, %r11

	SCMP	%rax, %r9
	SCMP	%rcx, %r10
	SCMP	%rdx, %r11
	SCMP	%r8, %rbx

	SCMP	%rdx, %r9
	SCMP	%r8, %r10

	SCMP	%rcx, %rdx
	SCMP	%r8, %r9
	SCMP	%r10, %r11

	mov	%rax, 0(%rsi)
	mov	%rcx, 8(%rsi)
	mov	%rdx, 16(%rsi)
	mov	%r8, 24(%rsi)
	mov	%r9, 32(%rsi)
	mov	%r10, 40(%rsi)
	mov	%r11, 48(%rsi)
	mov	%rbx, 56(%rsi)

	add	$64, %rsi
	dec	%rdi
	jne	.Lscloop

.Lret:
	pop	%rbp
	pop	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
