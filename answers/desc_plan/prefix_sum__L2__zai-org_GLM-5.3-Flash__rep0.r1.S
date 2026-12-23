/* prefix_sum(long n, const long *a, long *out) — System V AMD64, GNU assembler, AT&T syntax.
 *
 * Computes inclusive prefix sums: out[i] = a[0] + ... + a[i], 0 <= i < n.
 *
 * 4 elements per main-loop iteration (two XMM registers, two 64-bit lanes each).
 * The within-block prefix is built in registers, the scalar carry from all
 * previous blocks is broadcast and added, and each half-block is written with
 * one unaligned 16-byte store. A scalar loop (same running carry in RAX)
 * handles the n mod 4 tail elements.
 *
 * Fix vs. previous version: forms the (0, a_b) lane-shift vector with
 * pxor + punpcklqdq instead of `psllq $64`.  The immediate/fixed shift count
 * of PSLLQ is masked to 6 bits, so a requested shift of 64 becomes 0 and the
 * old code doubled every element instead of shifting the low lane upward.
 *
 * Entry:  RDI = n, RSI = a, RDX = out   (all caller-saved)
 * Uses:   RCX = remaining count, RAX = running scalar carry, R8 = scratch,
 *         XMM0/XMM1 block data, XMM2/XMM3/XMM4/XMM5 temporaries.
 * No callee-saved registers, no stack frame, no calls.
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	movq	%rdi, %rcx		/* RCX = remaining elements */
	xorl	%eax, %eax		/* RAX = scalar carry, starts at 0 */

	/* ---- main vector loop: process blocks of 4 elements ---- */
.Lloop:
	cmpq	$4, %rcx
	jb	.Ltail			/* fewer than 4 elements left -> scalar tail */

	/* Load the block: XMM0 = (a_b, a_{b+1}), XMM1 = (a_{b+2}, a_{b+3}). */
	movdqu	(%rsi), %xmm0
	movdqu	16(%rsi), %xmm1

	/* Build (0, a_b): dst = zero, src = XMM0 -> dest[63:0]=0, dest[127:64]=a_b. */
	movdqa	%xmm0, %xmm2
	pxor	%xmm3, %xmm3
	punpcklqdq %xmm2, %xmm3		/* (0, a_b) */

	/* Within-low-half prefix: XMM0 = (s0, s1), s0 = a_b, s1 = a_b + a_{b+1}. */
	paddq	%xmm3, %xmm0

	/* Broadcast s1 into both lanes of XMM3 (to chain into the upper half). */
	movdqa	%xmm0, %xmm3
	punpckhqdq %xmm3, %xmm3		/* (s1, s1) */

	/* Build carry broadcast (c, c) in XMM4. */
	movq	%rax, %xmm4
	punpcklqdq %xmm4, %xmm4

	/* Add carry and store the low half: out_b = c + s0, out_{b+1} = c + s1. */
	paddq	%xmm4, %xmm0
	movdqu	%xmm0, (%rdx)

	/* Build (0, a_{b+2}). */
	movdqa	%xmm1, %xmm2
	pxor	%xmm5, %xmm5
	punpcklqdq %xmm2, %xmm5		/* (0, a_{b+2}) */

	/* Within-upper-half prefix: (a_{b+2}, a_{b+2} + a_{b+3}). */
	paddq	%xmm5, %xmm1

	/* Chain across halves: add (s1, s1)
	 * -> XMM1 = (s2, s3), s2 = a_b+a_{b+1}+a_{b+2}, s3 = total of block. */
	paddq	%xmm3, %xmm1

	/* Add carry and store the high half: out_{b+2} = c + s2, out_{b+3} = c + s3. */
	paddq	%xmm4, %xmm1
	movdqu	%xmm1, 16(%rdx)

	/* Update the scalar carry: c_new = c + s3 = high qword of XMM1. */
	movdqa	%xmm1, %xmm2
	psrlq	$64, %xmm2
	movq	%xmm2, %rax

	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lloop

	/* ---- scalar tail: 0..3 remaining elements ---- */
.Ltail:
	testq	%rcx, %rcx
	je	.Ldone
	movq	(%rsi), %r8		/* a_i */
	addq	%r8, %rax		/* c += a_i -> inclusive prefix out_i */
	movq	%rax, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jmp	.Ltail

.Ldone:
	ret
	.size	prefix_sum, . - prefix_sum
