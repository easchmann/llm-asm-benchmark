/*
 * sort8(long n, long *a)  --  System V AMD64, GNU assembler, AT&T syntax.
 *
 * Every group of 8 consecutive elements is sorted ascending in place,
 * implemented with the 19 comparator network literally, comparator by
 * comparator, in the reference order (a comparator (i,j) writes min to the
 * lower index and max to the higher index).
 *
 * Register map in the hot loop:
 *   rsi : pointer to the current group (advances by 64 bytes)
 *   rdx : byte pointer one past the whole groups (a + (n & ~7)*8)
 *   rdi : leftover element count (n & 7) for the defensive scalar tail
 *   ymm0: X = v[0..3]        ymm1: Y = v[4..7]
 *   ymm2: scratch (swapped copy / broadcast of the higher value)
 *   ymm3: scratch (compare mask / uniform decision)
 *   ymm4: scratch (broadcast of the lower value)
 *   ymm5: scratch (lane mask / copy of X)
 *
 * Only AVX2 is used (vpermq, vpcmpgtq, vpblendvb, vpand); AVX-512 is never
 * touched and no function is called.
 */

	.file	"sort8.S"
	.text
	.globl	sort8
	.type	sort8, @function
	.p2align 4
sort8:
	/* rdi = n, rsi = a */
	testq	%rdi, %rdi
	jle	.Lret				/* n <= 0: nothing to do */

	movq	%rdi, %rax
	andq	$-8, %rax			/* elements covered by whole groups */
	leaq	(%rsi, %rax, 8), %rdx		/* end of the whole-group region */
	andq	$7, %rdi			/* leftover count, 0..7 */

	cmpq	%rdx, %rsi
	jae	.Ltail

	.p2align 4
.Lgroup:
	vmovdqu	(%rsi), %ymm0			/* X = v[0..3] */
	vmovdqu	32(%rsi), %ymm1			/* Y = v[4..7] */

	/* ---- NET 0 : (0,1)   X lanes 0,1 -------------------------------- */
	vpermq		$0xE1, %ymm0, %ymm2	/* W = X with lanes 0,1 swapped  */
	vpcmpgtq	%ymm2, %ymm0, %ymm3	/* lane0 = (v0 > v1)             */
	vpermq		$0x00, %ymm3, %ymm3	/* broadcast the decision        */
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	/* ---- NET 1 : (2,3)   X lanes 2,3 -------------------------------- */
	vpermq		$0xB4, %ymm0, %ymm2	/* W = X with lanes 2,3 swapped  */
	vpcmpgtq	%ymm2, %ymm0, %ymm3	/* lane2 = (v2 > v3)             */
	vpermq		$0xAA, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	/* ---- NET 2 : (4,5)   Y lanes 0,1 -------------------------------- */
	vpermq		$0xE1, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3	/* lane0 = (v4 > v5)             */
	vpermq		$0x00, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	/* ---- NET 3 : (6,7)   Y lanes 2,3 -------------------------------- */
	vpermq		$0xB4, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3	/* lane2 = (v6 > v7)             */
	vpermq		$0xAA, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	/* ---- NET 4 : (0,2)   X lanes 0,2 -------------------------------- */
	vpermq		$0xC6, %ymm0, %ymm2	/* W = X with lanes 0,2 swapped  */
	vpcmpgtq	%ymm2, %ymm0, %ymm3	/* lane0 = (v0 > v2)             */
	vpermq		$0x00, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	/* ---- NET 5 : (1,3)   X lanes 1,3 -------------------------------- */
	vpermq		$0x6C, %ymm0, %ymm2	/* W = X with lanes 1,3 swapped  */
	vpcmpgtq	%ymm2, %ymm0, %ymm3	/* lane1 = (v1 > v3)             */
	vpermq		$0x55, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	/* ---- NET 6 : (4,6)   Y lanes 0,2 -------------------------------- */
	vpermq		$0xC6, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3	/* lane0 = (v4 > v6)             */
	vpermq		$0x00, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	/* ---- NET 7 : (5,7)   Y lanes 1,3 -------------------------------- */
	vpermq		$0x6C, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3	/* lane1 = (v5 > v7)             */
	vpermq		$0x55, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	/* ---- NET 8 : (1,2)   X lanes 1,2 -------------------------------- */
	vpermq		$0xD8, %ymm0, %ymm2	/* W = X with lanes 1,2 swapped  */
	vpcmpgtq	%ymm2, %ymm0, %ymm3	/* lane1 = (v1 > v2)             */
	vpermq		$0x55, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm0, %ymm0

	/* ---- NET 9 : (5,6)   Y lanes 1,2 -------------------------------- */
	vpermq		$0xD8, %ymm1, %ymm2
	vpcmpgtq	%ymm2, %ymm1, %ymm3	/* lane1 = (v5 > v6)             */
	vpermq		$0x55, %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm2, %ymm1, %ymm1

	/* ---- NET 10 : (0,4)  X lane 0 vs Y lane 0 ------------------------ */
	vmovdqa		%ymm0, %ymm5		/* keep the original X           */
	vpcmpgtq	%ymm1, %ymm0, %ymm3	/* lane0 = (v0 > v4)             */
	vpand		sort8_lm0(%rip), %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm0	/* v0 = min           */
	vpblendvb	%ymm3, %ymm5, %ymm1, %ymm1	/* v4 = max           */

	/* ---- NET 11 : (3,7)  X lane 3 vs Y lane 3 ------------------------ */
	vmovdqa		%ymm0, %ymm5
	vpcmpgtq	%ymm1, %ymm0, %ymm3	/* lane3 = (v3 > v7)             */
	vpand		sort8_lm3(%rip), %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm0	/* v3 = min           */
	vpblendvb	%ymm3, %ymm5, %ymm1, %ymm1	/* v7 = max           */

	/* ---- NET 12 : (1,5)  X lane 1 vs Y lane 1 ------------------------ */
	vmovdqa		%ymm0, %ymm5
	vpcmpgtq	%ymm1, %ymm0, %ymm3	/* lane1 = (v1 > v5)             */
	vpand		sort8_lm1(%rip), %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm0	/* v1 = min           */
	vpblendvb	%ymm3, %ymm5, %ymm1, %ymm1	/* v5 = max           */

	/* ---- NET 13 : (2,6)  X lane 2 vs Y lane 2 ------------------------ */
	vmovdqa		%ymm0, %ymm5
	vpcmpgtq	%ymm1, %ymm0, %ymm3	/* lane2 = (v2 > v6)             */
	vpand		sort8_lm2(%rip), %ymm3, %ymm3
	vpblendvb	%ymm3, %ymm1, %ymm0, %ymm0	/* v2 = min           */
	vpblendvb	%ymm3, %ymm5, %ymm1, %ymm1	/* v6 = max           */

	/* ---- NET 14 : (1,4)  X lane 1 vs Y lane 0 ------------------------ */
	vpermq		$0x00, %ymm1, %ymm2	/* Q = broadcast v4              */
	vpermq		$0x55, %ymm0, %ymm4	/* P = broadcast v1              */
	vpcmpgtq	%ymm2, %ymm4, %ymm3	/* C = (v1 > v4)                 */
	vpand		sort8_lm1(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0	/* v1 = min           */
	vpand		sort8_lm0(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm4, %ymm1, %ymm1	/* v4 = max           */

	/* ---- NET 15 : (3,6)  X lane 3 vs Y lane 2 ------------------------ */
	vpermq		$0xAA, %ymm1, %ymm2	/* Q = broadcast v6              */
	vpermq		$0xFF, %ymm0, %ymm4	/* P = broadcast v3              */
	vpcmpgtq	%ymm2, %ymm4, %ymm3	/* C = (v3 > v6)                 */
	vpand		sort8_lm3(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0	/* v3 = min           */
	vpand		sort8_lm2(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm4, %ymm1, %ymm1	/* v6 = max           */

	/* ---- NET 16 : (2,4)  X lane 2 vs Y lane 0 ------------------------ */
	vpermq		$0x00, %ymm1, %ymm2	/* Q = broadcast v4              */
	vpermq		$0xAA, %ymm0, %ymm4	/* P = broadcast v2              */
	vpcmpgtq	%ymm2, %ymm4, %ymm3	/* C = (v2 > v4)                 */
	vpand		sort8_lm2(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0	/* v2 = min           */
	vpand		sort8_lm0(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm4, %ymm1, %ymm1	/* v4 = max           */

	/* ---- NET 17 : (3,5)  X lane 3 vs Y lane 1 ------------------------ */
	vpermq		$0x55, %ymm1, %ymm2	/* Q = broadcast v5              */
	vpermq		$0xFF, %ymm0, %ymm4	/* P = broadcast v3              */
	vpcmpgtq	%ymm2, %ymm4, %ymm3	/* C = (v3 > v5)                 */
	vpand		sort8_lm3(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0	/* v3 = min           */
	vpand		sort8_lm1(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm4, %ymm1, %ymm1	/* v5 = max           */

	/* ---- NET 18 : (3,4)  X lane 3 vs Y lane 0 ------------------------ */
	vpermq		$0x00, %ymm1, %ymm2	/* Q = broadcast v4              */
	vpermq		$0xFF, %ymm0, %ymm4	/* P = broadcast v3              */
	vpcmpgtq	%ymm2, %ymm4, %ymm3	/* C = (v3 > v4)                 */
	vpand		sort8_lm3(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm2, %ymm0, %ymm0	/* v3 = min           */
	vpand		sort8_lm0(%rip), %ymm3, %ymm5
	vpblendvb	%ymm5, %ymm4, %ymm1, %ymm1	/* v4 = max           */

	vmovdqu	%ymm0, (%rsi)
	vmovdqu	%ymm1, 32(%rsi)
	addq	$64, %rsi
	cmpq	%rdx, %rsi
	jb	.Lgroup

	/*
	 * Defensive path: if n is not a multiple of 8 (out of the stated
	 * precondition) the few leftover elements are sorted by a small
	 * insertion sort.  For every legal input rdi == 0 and this is skipped.
	 */
.Ltail:
	cmpq	$2, %rdi
	jb	.Lret
	leaq	(%rsi, %rdi, 8), %r11		/* one past the leftover block */
	leaq	8(%rsi), %rax			/* k = 1 (element pointer)     */
.Louter:
	cmpq	%r11, %rax
	jae	.Lret
	movq	(%rax), %rcx			/* tmp = a[k]                  */
	movq	%rax, %r8			/* j = k                       */
.Linner:
	cmpq	%rcx, -8(%r8)			/* a[j-1] ? tmp                */
	jle	.Lstore
	movq	-8(%r8), %r9
	movq	%r9, (%r8)			/* a[j] = a[j-1]               */
	subq	$8, %r8
	cmpq	%rsi, %r8
	ja	.Linner
.Lstore:
	movq	%rcx, (%r8)			/* a[j] = tmp                  */
	addq	$8, %rax
	jmp	.Louter

.Lret:
	vzeroupper
	ret
	.size	sort8, .-sort8

	/* one-qword-lane addressable masks (used as vpand operands) */
	.section	.rodata
	.p2align 5
sort8_lm0:	.quad	-1, 0, 0, 0
sort8_lm1:	.quad	0, -1, 0, 0
sort8_lm2:	.quad	0, 0, -1, 0
sort8_lm3:	.quad	0, 0, 0, -1

	.section	.note.GNU-stack,"",@progbits
