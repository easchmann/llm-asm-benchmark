/* prefix_sum(long n, const long *a, long *out) — System V AMD64, GNU assembler, AT&T syntax.
 *
 * Computes inclusive prefix sums: out[i] = a[0] + ... + a[i], 0 <= i < n.
 *
 * Strategy (per plan): process 4 elements per main-loop iteration with SSE2.
 * Each XMM register holds two 64-bit lanes, so two XMM registers cover one
 * 4-element block. Within-block prefix sums are computed entirely in
 * registers (no memory over-reads), the scalar running carry from all
 * previous blocks is broadcast and added lane-wise, and each half-block is
 * written with one 16-byte unaligned store. A scalar loop handles the tail
 * (n mod 4 elements), keeping the same running carry in RAX.
 *
 * Register usage at entry:
 *   RDI = n            -> copied to RCX (remaining element count)
 *   RSI = a            -> kept as read pointer, advances 32 bytes / iteration
 *   RDX = out          -> kept as write pointer, advances 32 bytes / iteration
 *   RAX = running scalar carry c (init 0)
 *   R8  = scalar scratch
 *   XMM0/XMM1 = block data, XMM2/XMM3 = temporaries, XMM4 = broadcast carry
 * No callee-saved registers are touched; no stack frame; no calls.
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

	/* Within-low-half prefix: add (0, a_b) to (a_b, a_{b+1})
	 * -> XMM0 = (s0, s1), s0 = a_b, s1 = a_b + a_{b+1}. */
	movdqa	%xmm0, %xmm2
	psllq	$64, %xmm2		/* (0, a_b) */
	paddq	%xmm2, %xmm0

	/* Broadcast s1 into both lanes of XMM3 (needed to seed the upper half). */
	movdqa	%xmm0, %xmm3
	punpckhqdq %xmm3, %xmm3		/* (s1, s1) */

	/* Build carry broadcast (c, c) in XMM4. */
	movq	%rax, %xmm4
	punpcklqdq %xmm4, %xmm4

	/* Add carry and store the low half: out_b = c + s0, out_{b+1} = c + s1. */
	paddq	%xmm4, %xmm0
	movdqu	%xmm0, (%rdx)

	/* Within-upper-half prefix: add (0, a_{b+2}) to (a_{b+2}, a_{b+3}). */
	movdqa	%xmm1, %xmm2
	psllq	$64, %xmm2		/* (0, a_{b+2}) */
	paddq	%xmm2, %xmm1

	/* Chain across halves: add (s1, s1)
	 * -> XMM1 = (s2, s3), s2 = a_b+a_{b+1}+a_{b+2}, s3 = total of block. */
	paddq	%xmm3, %xmm1

	/* Add carry and store the high half: out_{b+2} = c + s2, out_{b+3} = c + s3. */
	paddq	%xmm4, %xmm1
	movdqu	%xmm1, 16(%rdx)

	/* Update the scalar carry: c_new = c + s3 = high qword of (c, c+s3). */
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
