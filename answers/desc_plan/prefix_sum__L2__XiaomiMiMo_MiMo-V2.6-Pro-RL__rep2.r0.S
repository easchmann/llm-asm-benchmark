/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 *   out[i] = sum_{j=0..i} a[j]      for 0 <= i < n
 *
 * x86-64 Linux / System V ABI, GNU assembler (AT&T), AVX2 (no AVX-512).
 * Wrapper-free: no calls, no stack usage, no callee-saved registers touched.
 *
 * Plan (see below for the invariant used throughout):
 *   Stage 1: main loop   -> 8 elements per iteration (2 x 4-lane ymm blocks)
 *   Stage 2: if n & 4    -> one 4-lane ymm block
 *   Stage 3: scalar tail -> the remaining n & 3 elements
 *
 * Core primitive "scan4" on a ymm register V = [x0,x1,x2,x3] of int64:
 *   1) zero-filled right shift by one element:
 *        vpermq    $0x90          -> [x0, x0, x1, x2]
 *        vpblendd  $0x03 (zeros)  -> [ 0, x0, x1, x2]
 *        vpaddq                   -> [x0, x0+x1, x1+x2, x2+x3]
 *   2) zero-filled right shift by two elements:
 *        vperm2i128 $0x08         -> [ 0,  0, x0, x0+x1]
 *        vpaddq                   -> [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]
 *   Result is the *local* inclusive scan; add the running carry C broadcast
 *   in %ymm5 to obtain the true prefix sums.
 *
 * Invariant at loop starts: %ymm5 holds  broadcast(sum a[0..i-1])  and
 * %rcx = i (index of the next element to write).
 */

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

prefix_sum:
	/* rdi = n, rsi = a, rdx = out */

	vpxor	%ymm15, %ymm15, %ymm15		/* constant zero vector (for blends) */
	vpxor	%ymm5, %ymm5, %ymm5		/* carry C = 0   (broadcast)          */
	xorl	%ecx, %ecx			/* i = 0                              */

	movq	%rdi, %r8
	shrq	$3, %r8				/* 8-element iterations: n >> 3       */
	jz	.Lno8

	.p2align 4
.L8loop:
	/* ---- load a[i..i+7] ---- */
	vmovdqu	(%rsi, %rcx, 8), %ymm0		/* a[i   .. i+3] */
	vmovdqu	32(%rsi, %rcx, 8), %ymm3	/* a[i+4 .. i+7] */

	/* ---- scan4 on ymm0 ---- */
	vpermq	$0x90, %ymm0, %ymm1
	vpblendd $0x03, %ymm15, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vperm2i128 $0x08, %ymm0, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	/* ---- globalize block A: ymm0 += C ---- */
	vpaddq	%ymm5, %ymm0, %ymm0
	/* carry from block A into block B = prefix sum at i+3 = ymm0[3] */
	vpermq	$0xFF, %ymm0, %ymm2

	/* ---- scan4 on ymm3 ---- */
	vpermq	$0x90, %ymm3, %ymm1
	vpblendd $0x03, %ymm15, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm3, %ymm3
	vperm2i128 $0x08, %ymm3, %ymm3, %ymm1
	vpaddq	%ymm1, %ymm3, %ymm3

	/* ---- globalize block B: ymm3 += (C + sum a[i..i+3]) ---- */
	vpaddq	%ymm2, %ymm3, %ymm3

	/* ---- store out[i..i+7] ---- */
	vmovdqu	%ymm0, (%rdx, %rcx, 8)
	vmovdqu	%ymm3, 32(%rdx, %rcx, 8)

	/* new carry C = prefix sum at i+7 = ymm3[3] */
	vpermq	$0xFF, %ymm3, %ymm5

	addq	$8, %rcx
	decq	%r8
	jnz	.L8loop

.Lno8:
	/* ---- optional 4-element block: executed iff n & 4 != 0 ---- */
	testq	$4, %rdi
	jz	.Ltail_setup

	vmovdqu	(%rsi, %rcx, 8), %ymm0		/* a[i .. i+3], 32 bytes are in bounds */

	vpermq	$0x90, %ymm0, %ymm1
	vpblendd $0x03, %ymm15, %ymm1, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0
	vperm2i128 $0x08, %ymm0, %ymm0, %ymm1
	vpaddq	%ymm1, %ymm0, %ymm0

	vpaddq	%ymm5, %ymm0, %ymm0

	vmovdqu	%ymm0, (%rdx, %rcx, 8)
	vpermq	$0xFF, %ymm0, %ymm5		/* new carry C = prefix sum at i+3 */
	addq	$4, %rcx

.Ltail_setup:
	/* ---- scalar tail: the remaining n & 3 elements (0..3) ---- */
	vmovq	%xmm5, %rax			/* rax = running total C */

	cmpq	%rdi, %rcx
	jge	.Ldone
.Ltailloop:
	addq	(%rsi, %rcx, 8), %rax
	movq	%rax, (%rdx, %rcx, 8)
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Ltailloop

.Ldone:
	vzeroupper
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
