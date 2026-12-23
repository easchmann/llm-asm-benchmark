	.file	"sort8.S"

	.text

/*
 * void sort8(long n, long *a)
 *
 * For every 0 <= g < n/8 the eight longs a[8g..8g+7] are permuted in
 * place so that a[8g] <= a[8g+1] <= ... <= a[8g+7].  Groups are
 * independent; this is not a whole-array sort.
 *
 * System V AMD64:  rdi = n (long), rsi = a (long*);  no return value.
 *
 * Implementation:  AVX2 (256-bit) sorting network per group:
 *   1. load the two halves of the group              (ymm0 = A, ymm1 = B)
 *   2. sort A and B ascending (4-element network)
 *   3. reverse B  ->  A || B' is bitonic
 *   4. half-cleaner (element-wise min/max of A and B')
 *   5. sort the min vector and the max vector        (4-element network)
 *   6. store the two halves back in place.
 *
 * Only signed 64-bit compares (vpcmpgtq) and lane selects are used, so
 * negative values and duplicates are handled correctly.  No AVX-512,
 * no calls, only unaligned loads/stores from inside the array.
 *
 * Registers:
 *   rdi = n (intact), rsi = a (intact)
 *   r9  = running group pointer p
 *   r10 = end = a + 8*(n & ~7)   (byte address just past the groups)
 *   ymm0 = A , ymm1 = B / B' , ymm2 = permuted copy , ymm5 = compare mask
 *   ymm6 = element-wise min , ymm7 = element-wise max
 *   ymm3 = merge result L (4 smallest, ascending)
 *   ymm4 = merge result U (4 largest,  ascending)
 * All of them are caller-saved; no callee-saved register is used and
 * nothing is pushed, so no prologue/epilogue is needed.
 */

/*
 * SORT4ASC r -- sort the four 64-bit lanes of %ymm<r> ascending.
 *
 * 4-element sorting network:  (0,1) (2,3)  |  (0,2) (1,3)  |  (1,2)
 * Each stage is one vpermq + min/max + one constant blend, so the
 * whole macro is branch free.  Clobbers ymm2, ymm5, ymm6, ymm7.
 *
 * vpermq selectors (dest[i] = src[(imm>>(2*i))&3]):
 *   0xB1 -> (1,0,3,2)  swap adjacent pairs
 *   0x4E -> (2,3,0,1)  swap halves
 *   0xD8 -> (0,2,1,3)  swap the middle two lanes
 */
	.macro	SORT4ASC r
	/* ---- stage 1: comparators (0,1) and (2,3) --------------------- */
	vpermq		$0xB1, %ymm\r, %ymm2	/* t   = (v1,v0,v3,v2)       */
	vpcmpgtq	%ymm2, %ymm\r, %ymm5	/* mask = (%ymm<r> > t)      */
	vpblendvpd	%ymm5, %ymm2, %ymm\r, %ymm6	/* ymm6 = min(v,t)   */
	vpblendvpd	%ymm5, %ymm\r, %ymm2, %ymm7	/* ymm7 = max(v,t)   */
	vpblendd	$0xCC, %ymm7, %ymm6, %ymm\r	/* lanes 1,3 from max */
	/* ---- stage 2: comparators (0,2) and (1,3) --------------------- */
	vpermq		$0x4E, %ymm\r, %ymm2	/* t   = (v2,v3,v0,v1)       */
	vpcmpgtq	%ymm2, %ymm\r, %ymm5
	vpblendvpd	%ymm5, %ymm2, %ymm\r, %ymm6
	vpblendvpd	%ymm5, %ymm\r, %ymm2, %ymm7
	vpblendd	$0xF0, %ymm7, %ymm6, %ymm\r	/* lanes 2,3 from max */
	/* ---- stage 3: comparator (1,2) -------------------------------- */
	vpermq		$0xD8, %ymm\r, %ymm2	/* t   = (v0,v2,v1,v3)       */
	vpcmpgtq	%ymm2, %ymm\r, %ymm5
	vpblendvpd	%ymm5, %ymm2, %ymm\r, %ymm6
	vpblendvpd	%ymm5, %ymm\r, %ymm2, %ymm7
	vpblendd	$0x30, %ymm7, %ymm6, %ymm\r	/* lane 2 from max   */
	.endm

	.p2align	4
	.globl	sort8
	.type	sort8, @function
sort8:
	/* rdi = n, rsi = a --------------------------------------------- */
	movq	%rdi, %r10
	andq	$-8, %r10			/* r10 = n & ~7  (#elems in whole groups) */
	leaq	(%rsi,%r10,8), %r10		/* r10 = end = a + 8*(n & ~7)             */
	movq	%rsi, %r9			/* r9  = p = a (running group pointer)    */

	.p2align	4
.Lgroup:
	cmpq	%r10, %r9
	jae	.Ltail				/* no full group left                    */

	vmovdqu	(%r9), %ymm0			/* A = a[8g+0..8g+3]                     */
	vmovdqu	32(%r9), %ymm1			/* B = a[8g+4..8g+7]                     */

	SORT4ASC	0			/* A ascending                           */
	SORT4ASC	1			/* B ascending                           */

	/* bitonic merge of the two ascending quadruples                  */
	vpermq		$0x1B, %ymm1, %ymm1	/* B' = (b3,b2,b1,b0)  -> A||B' bitonic  */
	vpcmpgtq	%ymm1, %ymm0, %ymm5	/* mask = A > B'   (signed)              */
	vpblendvpd	%ymm5, %ymm1, %ymm0, %ymm3	/* L = min(A,B') : 4 smallest */
	vpblendvpd	%ymm5, %ymm0, %ymm1, %ymm4	/* U = max(A,B') : 4 largest  */
	vpxor		%ymm0, %ymm0, %ymm0	/* keep ymm0/ymm1 dead & zero (optional) */

	SORT4ASC	3			/* L ascending                           */
	SORT4ASC	4			/* U ascending, all of U >= all of L     */

	vmovdqu	%ymm3, (%r9)			/* store the 4 smallest                  */
	vmovdqu	%ymm4, 32(%r9)			/* store the 4 largest                   */

	addq	$64, %r9			/* next group: 8 longs = 64 bytes        */
	jmp	.Lgroup

	/*
	 * Defensive tail for n not divisible by 8 (never taken for valid
	 * input, where n is a positive multiple of 8).  The remaining
	 * r = n & 7 elements start exactly at "end" and are sorted with a
	 * scalar insertion sort that only ever touches the array itself.
	 */
.Ltail:
	movq	%rdi, %rdx
	andq	$7, %rdx			/* r = n & 7  (0..7)                     */
	movq	$1, %rcx			/* i = 1                                 */
.Louter:
	cmpq	%rdx, %rcx
	jae	.Ldone				/* i >= r -> finished                    */
	movq	(%r10,%rcx,8), %rax		/* key = tail[i]                         */
	leaq	-1(%rcx), %r8			/* j = i-1                               */
.Linner:
	testq	%r8, %r8
	js	.Linsert			/* j < 0 -> insert key at position j+1   */
	movq	(%r10,%r8,8), %r11		/* tail[j]                               */
	cmpq	%rax, %r11
	jle	.Linsert			/* tail[j] <= key -> stable insert       */
	movq	%r11, 8(%r10,%r8,8)		/* tail[j+1] = tail[j]                   */
	decq	%r8
	jmp	.Linner
.Linsert:
	movq	%rax, 8(%r10,%r8,8)		/* tail[j+1] = key                       */
	incq	%rcx
	jmp	.Louter

.Ldone:
	vzeroupper				/* no AVX-SSE penalty for the caller     */
	ret

	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
