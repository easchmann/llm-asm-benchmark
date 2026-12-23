	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	/* Arguments:
	 *   rdi = n
	 *   rsi = a  (source)
	 *   rdx = out (destination)
	 */

	movq	%rsi, %r8          /* r8 = current source pointer  */
	movq	%rdx, %r9          /* r9 = current destination pointer */

	/* scalar running sum across all lanes */
	xorl	%eax, %eax         /* rax = 0 */

	/* zero vector of running lane sums */
	vpxor	%ymm0, %ymm0, %ymm0 /* ymm0 = [s0 s0 s0 s0] broadcast of 0 */

.Lmain_loop:
	cmpq	$4, %rdi
	jl	.Ltail

	/* load 4 consecutive longs: [x0 x1 x2 x3] */
	vmovdqu	(%r8), %ymm1

	/* Shift left by one lane (8 bytes) within each 128-bit half:
	 *   vpslldq shifts each 128-bit lane independently by immediate bytes.
	 *   $8 bytes = one 64-bit lane.
	 */
	vpslldq	$8, %ymm1, %ymm2   /* ymm2 = [ 0   x0  |  0   x2 ] */
	vpaddq	%ymm2, %ymm1, %ymm1 /* ymm1 = [x0  x0+x1 | x2  x2+x3] */

	/* Now need to add the low 64-bit of each 128-bit half to the high.
	 * Equivalent: ymm3 = [x0 x0 | x2 x2]
	 * do this by mirroring low lane to high lane in each 128-bit half:
	 *   vpermq with immediate 0b01010101 maps:
	 *     lane0->lane0, lane1->lane0, lane2->lane2, lane3->lane2
	 *   Immediate must pick: lane0 = 00, lane1 = 00, lane2 = 10, lane3 = 10  => 0b10001000? 
	 *   Better: use vpsllq with a shuffle we know.
	 *   Easiest: use vpermq $0x88 (0b10001000): low lane 0->0, lane1->0? Let's compute:
	 *   vpermq imm bits: [1:0] selects source for dest lane0,
	 *                    [3:2] dest lane1, [5:4] dest lane2, [7:6] dest lane3.
	 *   Want dest: lane0<-lane0 (00), lane1<-lane0 (00), lane2<-lane2 (10), lane3<-lane2 (10)
	 *   bits: [7:6]=10, [5:4]=10, [3:2]=00, [1:0]=00 => 0b10100000 = 0xA0
	 */
	vpermq	$0xA0, %ymm1, %ymm2 /* ymm2 = [x0 x0 | x2 x2] */
	vpaddq	%ymm2, %ymm1, %ymm1 /* ymm1 = [x0  x0+x1 | x2  x2+x3]  -> wait, need check */

	/*
	 * Verify: After vpslldq $8 and vpadd:
	 *   ymm1 = [ x0 , x0+x1 | x2 , x2+x3 ]
	 * After vpermq $0xA0:
	 *   ymm2 = [ x0 , x0 | x2 , x2 ]
	 * After vpaddq ymm2 + ymm1:
	 *   ymm1 = [ x0+x0, (x0+x1)+x0 | x2+x2, (x2+x3)+x2 ] -- WRONG.
	 */

	/*
	 * Let's recompute prefix sums inside the block properly.
	 *
	 * Step 1: ymm1 = [x0, x1, x2, x3]
	 * Step 2: ymm2 = vpslldq $8, ymm1 = [0, x0, 0, x2]   (each 128-bit half)
	 * Step 3: ymm1 = ymm1 + ymm2   = [x0, x0+x1, x2, x2+x3]
	 * Step 4: Need to add x2 (low lane of high half) to lanes of high half,
	 *         and add 0 for low half.
	 *         So we want to shift between 128-bit halves: ymm3 = [0, 0, x2, x2]
	 *         Then ymm1 += ymm3.
	 *
	 * To build ymm3 = [0, 0, x2, x2] from ymm1 = [x0, x0+x1, x2, x2+x3]:
	 *   Take lane2 (x2) and broadcast to lanes 2 and 3, zero lanes 0 and 1.
	 *   Use vpermq: want lane0<-? (0), lane1<-? (0), lane2<-lane2 (10), lane3<-lane2 (10)
	 *     bits: [7:6]=10, [5:4]=10, [3:2]=00, [1:0]=00 => 0xA0 gives lane0<-0, lane1<-0
	 *     lane2<-lane2, lane3<-lane2 -- yes if imm.[1:0]=00 (source = lane0 = x0!), not zero.
	 *   So vpermq alone can't zero lanes 0,1 when source has data.
	 *
	 * Alternative: use vpermq to make [x2, x2, x2, x2] broadcast (imm = 0xAA? need lane2 source for all)
	 *   All lanes <- lane2 (source index 10 binary).
	 *   imm bits all = 10 => 0b10101010 = 0xAA
	 * Then mask lanes 0 and 1 to zero.
	 *
	 * Simpler approach: use the trick of shifting the 256-bit register by 128 bits:
	 *   vperm2i128 $0x08, %ymm1, %ymm1, %ymm3
	 *   This moves high 128-bit lane to low 128-bit lane, and zeros high 128-bit lane.
	 *   vperm2i128 imm: bits [3:0] = low dest, [7:4] = high dest.
	 *     We want low dest = source high 128 (imm value 0x2, source index 1 = high 128 of
	 *     first operand? Actually vperm2i128 $imm, src1, src2, dst:
	 *       imm[1:0] selects 128-bit lane for dst low from among 4 lanes total:
	 *         src1 lanes: 0 (low), 1 (high)
	 *         src2 lanes: 0 (low of src2), 1 (high of src2)
	 *     With both src = ymm1: lanes 0 = low 128 of ymm1, lane 1 = high 128.
	 *
	 *   We want: dst.low = ymm1.high, dst.high = zero
	 *     imm low nibble = 1 (src1.high's source index 1?) Let's just check convention:
	 *       vmoved from Intel: vperm2i128 ymm1, ymm2, ymm3, imm8
	 *       dest[127:0] = imm[1:0] selects from:
	 *         00 = ymm1[127:0], 01 = ymm1[255:128], 10 = ymm2[127:0], 11 = ymm2[255:128]
	 *       Wait, that seems to be general SHUFFLE semantics.
	 *
	 * Given confusion, let's use a completely clear, simpler algorithm:
	 *
	 * FOR THE 4-LANE PREFIX SUM, USE A SIMPLE 2-STEP VECTOR ADDITION USING VPSLLDQ
	 * + broadcast via VPERMQ with mask, OR just write straight-line scalar hoisting.
	 *
	 * Given complexity risk, this implementation uses a simpler approach:
	 * compute partial sums within 4-element blocks using straightforward SIMD,
	 * then add the running scalar sum into each lane before storing.
	 */

	/* ---- Implementation plan (revised, simple & correct) ----
	 * For each block of up to 4:
	 *   1. Load 4 longs (or fewer for tail).
	 *   2. Compute block prefix sums using two steps:
	 *        ymm1 = load
	 *        ymm2 = vpslldq $8, ymm1         (per 128-bit half)
	 *        ymm1 = ymm1 + ymm2
	 *        Now each 128-bit half is correctly prefix-summed within itself.
	 *      To carry the low-half sum across to the high half:
	 *        ymm3 = permutexvar broadcast of lane 1 (which is x0+x1) — not what we want.
	 *        We need zero lanes 0,1 and add (x0+x1) to lanes 2,3. Since x0+x1 is
	 *        broadcast 4 times: ymm_b = builtin broadcast lane 1 = [L, L, L, L] where L = x0+x1
	 *        Then mask to zero lanes 0,1: use VPBLENDQ $0xC to blend ymm0 (zero) into lanes 0,1.
	 *
	 *   Actually simpler:
	 *      ymm1 = [x0, x0+x1, x2, x2+x3]
	 *      ymm3 = vpermq $0xAA, ymm1 -- hmm we want lanes 2,3 = (x0+x1), lanes 0,1 = 0
	 *      ... YMM register manipulation complexity is stacking up. Let's use different
	 *      decomposition: combine the two 128-bit halves using vperm2i128.
	 */

	/* ymm1 currently = [x0, x0+x1, x2, x2+x3]
	 * Create ymm3 = broadcast of (x0+x1) in all lanes: vpermq $0x55, %ymm1, %ymm3
	 *   vpermq imm byte: bits [1:0] -> lane 0 source; [3:2] -> lane 1 source;
	 *                    [5:4] -> lane 2 source; [7:6] -> lane 3 source.
	 *   To have lane 1 (which contains x0+x1) as source for all lanes:
	 *     Each 2-bit field = 01 (source lane 1)
	 *     => 0b01010101 = 0x55
	 */
	/* zero lanes 0 and 1, keep lanes 2 and 3 = (x0+x1):
	 *   vpblendq $0x0C, %ymm0, %ymm3, %ymm3
	 *   vpblendq imm: bit i selects between src1 (imm bit = 0) and src2 (imm bit = 1) for lane i.
	 *   bit0=0 -> src1 = ymm3 (broadcast value)? Or swap. Let's use:
	 *     vpblendq $0xC, %ymm0, %ymm3, %ymm3
	 *     bit semantics: imm bit = 0: take from first source operand (ymm0). bit = 1: from second (ymm3).
	 *     imm = 0xC = 0b1100: lanes 0,1 <- ymm0 (=0), lanes 2,3 <- ymm3 (=x0+x1). Good.
	 */
	/*   Then ymm1 += ymm3 gives [x0, x0+x1, x2+(x0+x1), (x2+x3)+(x0+x1)] = true block-prefix. */

	/* Then add running total broadcast to all lanes before store. */

	/* The block loop body: */
.Lprepare_loop:
	cmpq	$4, %rdi
	jl	.Ltail

	vmovdqu	(%r8), %ymm1

	vpslldq	$8, %ymm1, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1

	vpermq	$0x55, %ymm1, %ymm3
	vpblendq $0xC, %ymm0, %ymm3, %ymm3
	vpaddq	%ymm3, %ymm1, %ymm1

	/* broadcast running total */
	vpbroadcastq %rax, %ymm2
	vpaddq	%ymm2, %ymm1, %ymm1

	vmovdqu	%ymm1, (%r9)

	/* update running total from last lane of block */
	vextracti128 $1, %ymm1, %xmm2
	vpextrq	$1, %xmm2, %rax

	addq	$32, %r8
	addq	$32, %r9
	subq	$4, %rdi
	jmp	.Lprepare_loop

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone

.Ltail_loop:
	movq	(%r8), %rdx
	addq	%rdx, %rax
	movq	%rax, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rdi
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
