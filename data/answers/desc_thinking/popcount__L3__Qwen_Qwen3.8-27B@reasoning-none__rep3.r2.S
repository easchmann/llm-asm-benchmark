	.text
	.globl popcount
	.type popcount, @function
popcount:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%rbx

	/*
	   System V x86-64 calling convention:
	   rdi = n
	   rsi = a
	   rdx = counts
	*/
	movq	%rdi, %r12	/* r12 = n */
	movq	%rsi, %r13	/* r13 = a */
	movq	%rdx, %r14	/* r14 = counts */

	cmpq	$0, %r12
	jle	.Ldone

	/* Process in chunks of 4 elements (32 bytes) using YMM registers */
	movq	%r13, %r10	/* r10 = pointer into a */
	movq	%r14, %r11	/* r11 = pointer into counts */
	movq	%r12, %r15	/* r15 = remaining elements */

	/* Compute number of full groups of 4 */
	movq	%r15, %rax
	sarq	$2, %rax	/* rax = n / 4 */
	movq	%rax, %r15	/* r15 = number of full groups of 4 */

.Lmain_loop:
	testq	$0, %r15
	jle	.Ltail

	/* Load 4 elements (32 bytes) from a */
	vmovdqu	0(%r10), %ymm0

	/* Compute popcount for each 64-bit lane in ymm0 */
	/* Step 1: Combine adjacent pairs */
	vpcmpeqq	%ymm0, %ymm0, %xmm8
	vpxor	%ymm0, %ymm0, %xmm8
	movd	$0x55555555, %xmm8
	vpbroadcastd	%xmm8, %ymm8
	vpand	%ymm0, %ymm8, %ymm9
	vpsubq	%ymm9, %ymm0, %ymm10
	vpsrlq	$1, %ymm10, %ymm10
	vpaddq	%ymm9, %ymm10, %ymm11

	/* Step 2: Combine adjacent quads */
	movd	$0x33333333, %xmm8
	vpbroadcastd	%xmm8, %ymm8
	vpand	%ymm11, %ymm8, %ymm9
	vpsubq	%ymm9, %ymm11, %ymm10
	vpsrlq	$2, %ymm10, %ymm10
	vpaddq	%ymm9, %ymm10, %ymm12

	/* Step 3: Combine adjacent quads */
	movd	$0x0f0f0f0f, %xmm8
	vpbroadcastd	%xmm8, %ymm8
	vpand	%ymm12, %ymm8, %ymm9
	vpsubq	%ymm9, %ymm12, %ymm10
	vpsrlq	$4, %ymm10, %ymm10
	vpaddq	%ymm9, %ymm10, %ymm13

	/* Now each byte in ymm13 has the popcount of the corresponding byte */
	/* Sum the 8 bytes in each 64-bit lane */
	vpunpcklbw	%ymm13, %ymm13, %ymm14
	vpunpckhbw	%ymm13, %ymm13, %ymm15
	vpaddb	%ymm14, %ymm15, %ymm14

	/* Now ymm14 has 4 bytes per 64-bit lane */
	vpunpcklbw	%ymm14, %ymm14, %ymm15
	vpunpckhbw	%ymm14, %ymm14, %ymm14
	vpaddb	%ymm15, %ymm14, %ymm15

	/* Now each 16-bit word in ymm15 contains the popcount for one 32-bit half */
	vpunpcklwd	%ymm15, %ymm15, %ymm14
	vpunpckhwd	%ymm15, %ymm15, %ymm15
	vpaddw	%ymm14, %ymm15, %ymm14

	/* Now each 32-bit word in ymm14 contains the popcount for one 64-bit element */
	/* Convert to 64-bit words */
	vpmovzxdq	%ymm14, %ymm14

	/* Store 4 results (32 bytes) to counts */
	vmovdqu	%ymm14, 0(%r11)

	/* Advance pointers and counters */
	addq	$32, %r10
	addq	$32, %r11
	decq	%r15
	jmp	.Lmain_loop

.Ltail:
	/* Process remaining elements (0 to 3) one at a time */
	movq	%r12, %rax
	sarq	$2, %rax
	imulq	$4, %rax, %rax
	cmpq	%rax, %r12
	je	.Ldone

.Ltail_loop:
	movq	(%r10), %rax
	popcntq	%rax, %rax
	movq	%rax, (%r11)
	addq	$8, %r10
	addq	$8, %r11
	decq	%r12
	testq	%r12, %r12
	jg	.Ltail_loop

.Ldone:
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size popcount, .-popcount
