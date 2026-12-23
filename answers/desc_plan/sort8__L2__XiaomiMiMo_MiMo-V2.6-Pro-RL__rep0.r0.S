/*
 * sort8(long n, long *a)  --  x86-64 Linux, System V ABI, GNU as (AT&T), AVX2
 *
 * Sorts every group of 8 consecutive longs in place:
 *      a[8g] <= a[8g+1] <= ... <= a[8g+7]     for all 0 <= g < n/8
 *
 * Concept of the vector path (per group of 64 bytes):
 *      %ymm0 = X = (a0,a1,a2,a3)        (lane i == a[8g+i], i = 0..3)
 *      %ymm1 = Y = (a4,a5,a6,a7)        (lane i == a[8g+4+i], i = 0..3)
 *
 *   Phase 1: sort X ascending, sort Y descending  -> 7-element-free bitonic seq
 *            (last group of 8 simple lane networks, see below).
 *   Phase 2: Batcher's bitonic merge
 *            distance 4 : (X_i , Y_i)  min -> X_i , max -> Y_i
 *            distance 2 : SN_A inside X and inside Y   (0,2)(1,3)
 *            distance 1 : SN_B inside X and inside Y   (0,1)(2,3)
 *   Store X, Y back.
 *
 * Nothing is called, no callee-saved register is touched, no stack memory is
 * used, all loads/stores are unaligned (vmovdqu) so no alignment assumption is
 * made anywhere.  The only "unusual" edge case (n not a multiple of 8) is
 * handled by a scalar insertion sort of the remaining elements.
 *
 * SCALAR NETWORKS used inside a ymm register (X = (x0,x1,x2,x3)):
 *   SN_B : compare-exchange (0,1)(2,3)   perm 0xB1 -> (x1,x0,x3,x2), blend 0x0A
 *   SN_A : compare-exchange (0,2)(1,3)   perm 0x4E -> (x2,x3,x0,x1), blend 0x0C
 *   SN_D : compare-exchange (0,3)(1,2)   perm 0x1B -> (x3,x2,x1,x0), blend 0x0C
 *   ("blend" masks put the MINIMUM at the lower index of each pair; the
 *    complemented masks (0x05 / 0x03) put the maximum at the lower index,
 *    i.e. they make each comparator point downwards = descending order.)
 *
 *   ascending  4-sort : SN_B , SN_A , SN_D
 *      (after SN_B,SN_A lane 0 holds the minimum and lane 3 the maximum,
 *       so SN_D's (0,3) comparator is a no-op and (1,2) finishes the sort)
 *   descending 4-sort : SN_B , SN_A , SN_D with blend masks 0x05,0x03,0x03
 *
 * CORRECTNESS OF PHASE 2 (Batcher's bitonic merge lemma): after phase 1 the
 * virtual sequence W = (X0..X3, Y0..Y3) is non-decreasing followed by
 * non-increasing, i.e. bitonic.  The distance-4 stage splits it into the four
 * minima (in X) and the four maxima (in Y); both halves are bitonic and every
 * minimum is <= every maximum.  Each half is then sorted by the bitonic merge
 * of length 4 (distance 2 stage SN_A, then distance 1 stage SN_B).  Hence the
 * stored pair (X,Y) is non-decreasing, which is exactly the required output
 * for this group; the groups are independent and the loop visits each of the
 * floor(n/8) groups exactly once.
 */

	.file	"sort8.S"
	.text

	/*
	 * STAGE(PERM, BLD, REG): one stage of the network on register REG.
	 *   vppermq : P = lane permutation of REG (involutive patterns)
	 *   vpcmpgtq: m = (REG > P)          (all-ones / all-zero per qword)
	 *   blend   : mn = min(REG,P), mx = max(REG,P)   (m selects P where set)
	 *   vblendpd: recombine with BLD (bit i set -> lane i takes mx)
	 */
	.macro	STAGE	PERM, BLD, REG
	vppermq		$\PERM, \REG, %ymm2		/* P  = permuted copy       */
	vpcmpgtq	%ymm2, \REG, %ymm3		/* m  = (REG > P)           */
	vblendvpd	%ymm3, %ymm2, \REG, %ymm4	/* mn = min(REG,P)          */
	vblendvpd	%ymm3, \REG, %ymm2, %ymm5	/* mx = max(REG,P)          */
	vblendpd	$\BLD, %ymm5, %ymm4, \REG	/* REG = recombination      */
	.endm

	.globl	sort8
	.type	sort8, @function
sort8:
	/* %rdi = n (turns into "remaining count"), %rsi = walking pointer */
	cmpq	$8, %rdi
	jl	.Ltail				/* n < 8 : scalar tail only */

	.p2align	4
.Lloop:
	vmovdqu	(%rsi),      %ymm0		/* X = a[8g+0..3]  */
	vmovdqu	32(%rsi),    %ymm1		/* Y = a[8g+4..7]  */

	/* ---- phase 1: X ascending ---- */
	STAGE	0xB1, 0x0A, %ymm0		/* SN_B: (0,1)(2,3) up */
	STAGE	0x4E, 0x0C, %ymm0		/* SN_A: (0,2)(1,3) up */
	STAGE	0x1B, 0x0C, %ymm0		/* SN_D: (0,3)(1,2) up */

	/* ---- phase 1: Y descending (same network, complementary blends) ---- */
	STAGE	0xB1, 0x05, %ymm1		/* SN_B down */
	STAGE	0x4E, 0x03, %ymm1		/* SN_A down */
	STAGE	0x1B, 0x03, %ymm1		/* SN_D down */

	/* ---- phase 2, distance 4 : (X_i , Y_i), min -> X_i, max -> Y_i ---- */
	vpcmpgtq	%ymm1, %ymm0, %ymm3		/* m        = (X > Y)       */
	vblendvpd	%ymm3, %ymm0, %ymm1, %ymm5	/* max part (= ymm5)        */
	vblendvpd	%ymm3, %ymm1, %ymm0, %ymm0	/* X        = min(X,Y)      */
	vmovdqa		%ymm5, %ymm1			/* Y        = max(X,Y)      */

	/* ---- phase 2, bitonic merge of the two length-4 bitonic halves ---- */
	STAGE	0x4E, 0x0C, %ymm0		/* X: distance 2 (0,2)(1,3) */
	STAGE	0x4E, 0x0C, %ymm1		/* Y: distance 2            */
	STAGE	0xB1, 0x0A, %ymm0		/* X: distance 1 (0,1)(2,3) */
	STAGE	0xB1, 0x0A, %ymm1		/* Y: distance 1            */

	vmovdqu	%ymm0, (%rsi)			/* a[8g+0..3] sorted        */
	vmovdqu	%ymm1, 32(%rsi)			/* a[8g+4..7] sorted        */

	addq	$64, %rsi			/* next group               */
	subq	$8, %rdi			/* 8 elements consumed      */
	cmpq	$8, %rdi
	jge	.Lloop

.Ltail:
	vzeroupper
	/*
	 * Scalar insertion sort of the %rdi elements starting at %rsi.
	 * (For n multiple of 8 this is reached with %rdi == 0 and does nothing.)
	 */
	cmpq	$2, %rdi
	jl	.Ldone
	movq	$1, %rdx			/* i = 1                    */
.Louter:
	cmpq	%rdi, %rdx			/* i < m ?                  */
	jge	.Ldone
	movq	(%rsi,%rdx,8), %rax		/* key = a[i]               */
	movq	%rdx, %rcx			/* j = i                    */
.Linner:
	testq	%rcx, %rcx			/* j == 0 ?                 */
	jz	.Lins
	movq	-8(%rsi,%rcx,8), %r8		/* a[j-1]                   */
	cmpq	%rax, %r8			/* a[j-1] <= key ?          */
	jle	.Lins
	movq	%r8, (%rsi,%rcx,8)		/* a[j] = a[j-1]            */
	decq	%rcx
	jmp	.Linner
.Lins:
	movq	%rax, (%rsi,%rcx,8)		/* a[j] = key               */
	incq	%rdx
	jmp	.Louter

.Ldone:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
