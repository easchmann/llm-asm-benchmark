/* popcount.S -- void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n, rsi = a, rdx = counts
 *
 * Counts the set bits of every 64-bit element of a[] and stores the
 * result in counts[].
 *
 * The vectorized path uses the AVX2 nibble-lookup (vpshufb) popcount
 * followed by vpsadbw against zero, which sums the per-byte counts
 * inside each 64-bit lane -- exactly what we need.  The scalar tail
 * uses the classic SWAR algorithm, so no POPCNT instruction (which is
 * not part of the allowed SSE2/AVX/AVX2 feature set) is required.
 */

	.section .rodata
	.align 32
.Llut:                          /* popcount of each 4-bit nibble, twice */
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
	.align 32
.Lmask:                         /* 0x0f in every byte */
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
	.byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

	.text
	.globl popcount
	.type popcount, @function
popcount:
	xorl	%eax, %eax		/* i = 0 */
	testq	%rdi, %rdi
	jle	.Ldone			/* defensive: nothing to do */

	cmpq	$4, %rdi
	jl	.Ltail_entry		/* fewer than 4 elements */

	vmovdqa	.Llut(%rip), %ymm0	/* nibble table      */
	vmovdqa	.Lmask(%rip), %ymm1	/* 0x0f byte mask    */
	vpxor	%xmm2, %xmm2, %xmm2	/* zero for vpsadbw  */

	/* ---------- main loop: 8 elements (two 256-bit vectors) ---------- */
	leaq	-7(%rdi), %rcx		/* limit8 = n - 7 */
	cmpq	%rcx, %rax
	jge	.Lcheck4

	.align 16
.Lloop8:
	vmovdqu	(%rsi,%rax,8), %ymm4
	vmovdqu	32(%rsi,%rax,8), %ymm7

	vpand	%ymm1, %ymm4, %ymm5	/* low nibbles  */
	vpsrlw	$4, %ymm4, %ymm6
	vpand	%ymm1, %ymm6, %ymm6	/* high nibbles */
	vpshufb	%ymm5, %ymm0, %ymm5
	vpshufb	%ymm6, %ymm0, %ymm6
	vpaddb	%ymm6, %ymm5, %ymm5	/* per-byte popcounts */
	vpsadbw	%ymm2, %ymm5, %ymm5	/* sum bytes within each qword */

	vpand	%ymm1, %ymm7, %ymm8
	vpsrlw	$4, %ymm7, %ymm9
	vpand	%ymm1, %ymm9, %ymm9
	vpshufb	%ymm8, %ymm0, %ymm8
	vpshufb	%ymm9, %ymm0, %ymm9
	vpaddb	%ymm9, %ymm8, %ymm8
	vpsadbw	%ymm2, %ymm8, %ymm8

	vmovdqu	%ymm5, (%rdx,%rax,8)
	vmovdqu	%ymm8, 32(%rdx,%rax,8)

	addq	$8, %rax
	cmpq	%rcx, %rax
	jl	.Lloop8

	/* ---------- 4 elements at a time ---------- */
.Lcheck4:
	leaq	-3(%rdi), %rcx		/* limit4 = n - 3 */
	cmpq	%rcx, %rax
	jge	.Ltail_entry

	.align 16
.Lloop4:
	vmovdqu	(%rsi,%rax,8), %ymm4
	vpand	%ymm1, %ymm4, %ymm5
	vpsrlw	$4, %ymm4, %ymm6
	vpand	%ymm1, %ymm6, %ymm6
	vpshufb	%ymm5, %ymm0, %ymm5
	vpshufb	%ymm6, %ymm0, %ymm6
	vpaddb	%ymm6, %ymm5, %ymm5
	vpsadbw	%ymm2, %ymm5, %ymm5
	vmovdqu	%ymm5, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jl	.Lloop4

	/* ---------- scalar remainder (0..3 elements), SWAR popcount ---------- */
.Ltail_entry:
	cmpq	%rdi, %rax
	jge	.Ldone

	.align 16
.Ltail:
	movq	(%rsi,%rax,8), %rcx

	movq	%rcx, %r8
	shrq	$1, %r8
	movabsq	$0x5555555555555555, %r9
	andq	%r9, %r8
	subq	%r8, %rcx		/* x -= (x>>1) & 0x5555... */

	movabsq	$0x3333333333333333, %r9
	movq	%rcx, %r8
	andq	%r9, %rcx
	shrq	$2, %r8
	andq	%r9, %r8
	addq	%r8, %rcx		/* 4-bit field sums */

	movq	%rcx, %r8
	shrq	$4, %r8
	addq	%r8, %rcx
	movabsq	$0x0f0f0f0f0f0f0f0f, %r9
	andq	%r9, %rcx		/* 8-bit field sums */

	movabsq	$0x0101010101010101, %r9
	imulq	%r9, %rcx
	shrq	$56, %rcx		/* horizontal byte sum */

	movq	%rcx, (%rdx,%rax,8)

	incq	%rax
	cmpq	%rdi, %rax
	jl	.Ltail

.Ldone:
	vzeroupper
	ret
	.size popcount, .-popcount

	.section .note.GNU-stack,"",@progbits
