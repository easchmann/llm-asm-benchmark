/*
 * sort8(long n, long *a)     --  x86-64 Linux, System V ABI, GNU as (AT&T), AVX2
 *
 * For every 0 <= g < n/8 the 8 longs
 *      a[8g+0] <= a[8g+1] <= ... <= a[8g+7]
 * are permuted into ascending order in place.  n and a are runtime values,
 * nothing is assumed about the alignment of a, and no other function is called.
 *
 * ---------------------------------------------------------------------------
 * Vector network for one group of 8 (64 bytes at the walking pointer %rsi):
 *
 *   %ymm0 = X = (w0,w1,w2,w3)   = a[8g+0 .. 8g+3]
 *   %ymm1 = Y = (w4,w5,w6,w7)   = a[8g+4 .. 8g+7]
 *
 *   1) sort X ascending and Y descending          ->  W = (X,Y) is bitonic
 *   2) distance-4 stage: (w_i , w_{i+4}) min -> w_i , max -> w_{i+4};
 *      this is purely lane-wise between %ymm0 and %ymm1 (no shuffle).
 *      Both halves stay bitonic and every minimum <= every maximum.
 *   3) distance-2 stage: compare-exchange (0,2),(1,3) inside X and inside Y
 *   4) distance-1 stage: compare-exchange (0,1),(2,3) inside X and inside Y
 *   5) store X, Y.
 * (Batcher's bitonic merge: after stage 2 each half is again bitonic and is
 *  merged by the length-4 bitonic merger, i.e. distance 2 then distance 1.)
 *
 * 4-lane sub-networks.  With REG = (x0,x1,x2,x3) and P = permuted copy of REG:
 *   SN_B : pairs (0,1)(2,3)   vpermpd 0xB1 -> P = (x1,x0,x3,x2)   blend 0x0A
 *   SN_A : pairs (0,2)(1,3)   vpermpd 0x4E -> P = (x2,x3,x0,x1)   blend 0x0C
 *   SN_D : pairs (0,3)(1,2)   vpermpd 0x1B -> P = (x3,x2,x1,x0)   blend 0x0C
 * The blend mask bits mark the lanes that receive the MAXIMUM of the pair, so
 * a mask with the minimum at the lower index of every pair is an ascending
 * stage; its complement (0x05 for SN_B, 0x03 for SN_A / SN_D) reverses the
 * comparator and yields a non-increasing order.
 *
 *   ascending  4-sort : SN_B, SN_A, SN_D   (blends 0x0A, 0x0C, 0x0C)
 *   descending 4-sort : SN_B, SN_A, SN_D   (blends 0x05, 0x03, 0x03)
 * (after SN_B,SN_A a lane 0 already holds the extreme element and lane 3 the
 *  other extreme, so SN_D's (0,3) comparator is a no-op and its (1,2) pair
 *  finishes the sort.)
 *
 * Each STAGE costs one vpermpd, one vpcmpgtq, two vblendvpd and one vblendpd:
 * 3 stages for X, 3 for Y, 1 cross register step, 2 stages for each of the two
 * bitonic halves.  Loads/stores are unaligned vmovdqu, so nothing depends on
 * alignment and no pre-loop peeling is needed.
 *
 * Edge cases: n <= 0 or n < 8 falls into the scalar path, which insertion
 * sorts exactly the remaining %rdi elements (%rdi = n mod 8 after the loop,
 * 0 when 8 | n) -- no element outside the array is ever read or written.
 */

	.file	"sort8.S"
	.text

	/*
	 * STAGE(PERM, BLD, REG):
	 *   P  = permuted (pairing) copy of REG
	 *   m  = (REG > P)  per qword          (vpcmpgtq, signed compare!)
	 *   mn = min(REG,P) , mx = max(REG,P)  (vblendvpd with mask m)
	 *   REG = lanes of BLD get mx, the others get mn
	 */
	.macro	STAGE	PERM, BLD, REG
	vpermpd		$\PERM, \REG, %ymm2		/* P  = perm(\REG)          */
	vpcmpgtq	%ymm2, \REG, %ymm3		/* m  = (\REG > P)          */
	vblendvpd	%ymm3, %ymm2, \REG, %ymm4	/* mn = min(\REG,P)         */
	vblendvpd	%ymm3, \REG, %ymm2, %ymm5	/* mx = max(\REG,P)         */
	vblendpd	$\BLD, %ymm5, %ymm4, \REG	/* recombine mn/mx          */
	.endm

	.globl	sort8
	.type	sort8, @function
sort8:
	/* %rdi = remaining element count, %rsi = walking pointer */
	cmpq	$8, %rdi
	jl	.Ltail				/* n < 8 : scalar path only */

	.p2align	4
.Lloop:
	vmovdqu	(%rsi),   %ymm0			/* X = a[8g+0..3]            */
	vmovdqu	32(%rsi), %ymm1			/* Y = a[8g+4..7]            */

	/* ---- phase 1: X ascending ---- */
	STAGE	0xB1, 0x0A, %ymm0		/* SN_B up : (0,1)(2,3)      */
	STAGE	0x4E, 0x0C, %ymm0		/* SN_A up : (0,2)(1,3)      */
	STAGE	0x1B, 0x0C, %ymm0		/* SN_D up : (0,3)(1,2)      */

	/* ---- phase 1: Y descending (same network, complemented blends) ---- */
	STAGE	0xB1, 0x05, %ymm1		/* SN_B down                 */
	STAGE	0x4E, 0x03, %ymm1		/* SN_A down                 */
	STAGE	0x1B, 0x03, %ymm1		/* SN_D down                 */

	/* ---- phase 2, distance 4: (X_i , Y_i), min -> X_i, max -> Y_i ---- */
	vpcmpgtq	%ymm1, %ymm0, %ymm3		/* m = (X > Y)               */
	vblendvpd	%ymm3, %ymm0, %ymm1, %ymm5	/* ymm5 = max(X,Y)           */
	vblendvpd	%ymm3, %ymm1, %ymm0, %ymm0	/* X    = min(X,Y)           */
	vmovdqa		%ymm5, %ymm1			/* Y    = max(X,Y)           */

	/* ---- phase 2: merge the two bitonic halves: distance 2, then 1 ---- */
	STAGE	0x4E, 0x0C, %ymm0		/* X: (0,2)(1,3)             */
	STAGE	0x4E, 0x0C, %ymm1		/* Y: (0,2)(1,3)             */
	STAGE	0xB1, 0x0A, %ymm0		/* X: (0,1)(2,3)             */
	STAGE	0xB1, 0x0A, %ymm1		/* Y: (0,1)(2,3)             */

	vmovdqu	%ymm0, (%rsi)			/* a[8g+0..3] sorted         */
	vmovdqu	%ymm1, 32(%rsi)			/* a[8g+4..7] sorted         */

	addq	$64, %rsi			/* next group                */
	subq	$8, %rdi			/* 8 elements consumed       */
	cmpq	$8, %rdi
	jge	.Lloop

.Ltail:
	vzeroupper
	/*
	 * Scalar insertion sort of the %rdi elements at %rsi.
	 * (For n multiple of 8 we reach here with %rdi == 0: nothing happens.)
	 */
	cmpq	$2, %rdi
	jl	.Ldone
	movq	$1, %rdx			/* i = 1                     */
.Louter:
	cmpq	%rdi, %rdx			/* i < m ?                   */
	jge	.Ldone
	movq	(%rsi,%rdx,8), %rax		/* key = a[i]                */
	movq	%rdx, %rcx			/* j = i                     */
.Linner:
	testq	%rcx, %rcx			/* j == 0 ?                  */
	jz	.Lins
	movq	-8(%rsi,%rcx,8), %r8		/* t = a[j-1]                */
	cmpq	%rax, %r8			/* t <= key ?                */
	jle	.Lins
	movq	%r8, (%rsi,%rcx,8)		/* a[j] = a[j-1]             */
	decq	%rcx
	jmp	.Linner
.Lins:
	movq	%rax, (%rsi,%rcx,8)		/* a[j] = key                */
	incq	%rdx
	jmp	.Louter

.Ldone:
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
