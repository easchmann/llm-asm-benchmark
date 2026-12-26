	.text
	.p2align	4
	.globl	lower_bound
	.type	lower_bound, @function

lower_bound:
	/*
	 * void lower_bound(long n, const long *sorted, long q,
	 *                  const long *keys, long *idx)
	 *
	 * rdi = n      -> r15
	 * rsi = sorted -> rbx
	 * rdx = q      -> r12 (keys still to process)
	 * rcx = keys   -> r13 (read pointer)
	 * r8  = idx    -> r14 (write pointer)
	 * rbp = T      = floor(log2(n)) + 1  (binary search levels)
	 */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r15		/* n            */
	movq	%rdx, %r12		/* keys left    */
	movq	%rcx, %r13		/* keys pointer */
	movq	%r8,  %r14		/* idx pointer  */

	/* T = floor(log2(n)) + 1 levels always reduce [0,n) to a point */
	movq	%r15, %rax
	bsrq	%rax, %rbp		/* n >= 1, so bsr is defined */
	incq	%rbp

	/* ---- AVX2 present and YMM state enabled by the OS? ---- */
	movl	$1, %eax
	cpuid
	movl	%ecx, %edx
	andl	$0x18000000, %edx	/* bit 27 OSXSAVE | bit 28 AVX */
	cmpl	$0x18000000, %edx
	jne	.Lfallback
	xorl	%ecx, %ecx
	xgetbv
	andl	$0x6, %eax		/* XMM + YMM state enabled */
	cmpl	$0x6, %eax
	jne	.Lfallback
	movl	$7, %eax
	xorl	%ecx, %ecx
	cpuid
	btl	$5, %ebx		/* AVX2 */
	jnc	.Lfallback

	movq	%rsi, %rbx		/* sorted (rsi is not clobbered by cpuid) */

	/* ---------- constants ---------- */
	vpcmpeqq	%ymm7, %ymm7, %ymm7	/* ymm7  = 0xff..ff (byte masks) */
	vpbroadcastq	%r15, %ymm8		/* ymm8  = n       */
	leaq	-1(%r15), %rax
	vpbroadcastq	%rax, %ymm9		/* ymm9  = n - 1   */
	movq	$1, %rax
	vpbroadcastq	%rax, %ymm14		/* ymm14 = 1       */

	/* ---- 4 keys at a time, each with its own binary search ---- */
	.p2align	4
.Lavx4:
	cmpq	$4, %r12
	jb	.Lavx4_done

	vmovdqu	(%r13), %ymm2			/* 4 keys              */
	vpxor	%ymm0, %ymm0, %ymm0		/* lo = 0 for all four */
	vmovdqa	%ymm8, %ymm1			/* hi = n              */
	movq	%rbp, %rcx			/* T levels            */

	.p2align	4
.Lavx4_level:
		/* mid = lo + (hi - lo) / 2 */
		vpsubq	%ymm0, %ymm1, %ymm3		/* hi - lo        */
		vpsrlq	$1, %ymm3, %ymm3
		vpaddq	%ymm0, %ymm3, %ymm10		/* mid            */

		/*
		 * Lanes that already converged may hold mid == n; keep every
		 * address used below inside sorted[] even though inactive
		 * lanes are masked out of the gather.
		 */
		vpcmpgtq	%ymm9, %ymm10, %ymm5		/* mid > n-1       */
		vpblendvb	%ymm5, %ymm9, %ymm10, %ymm10	/* mid = min(mid, n-1) */

		/* only lanes with lo < hi still need work */
		vpcmpgtq	%ymm0, %ymm1, %ymm5		/* active = hi > lo */
		vpgatherqq	%ymm5, (%rbx,%ymm10,8), %ymm4	/* v = sorted[mid] */

		/* lt = (v < key) == (key > v) */
		vpcmpgtq	%ymm4, %ymm2, %ymm6
		vpand	%ymm5, %ymm6, %ymm11		/* lo = mid+1 if active && lt  */
		vpxor	%ymm7, %ymm6, %ymm6		/* ~lt                         */
		vpand	%ymm5, %ymm6, %ymm12		/* hi = mid   if active && !lt */

		vpaddq	%ymm10, %ymm14, %ymm13		/* mid + 1 */
		vpblendvb	%ymm11, %ymm13, %ymm0, %ymm0
		vpblendvb	%ymm12, %ymm10, %ymm1, %ymm1

		decq	%rcx
		jnz	.Lavx4_level

	/* after T levels: lo == hi == lower bound */
	vmovdqu	%ymm0, (%r14)
	addq	$32, %r13
	addq	$32, %r14
	subq	$4, %r12
	jmp	.Lavx4

.Lavx4_done:
	vzeroupper

	/* ---- scalar path: remainder of the keys, or all keys without AVX2 ---- */
.Lfallback:
	movq	%rsi, %rbx		/* sorted */
.Lscalar:
	testq	%r12, %r12
	jz	.Ldone

	.p2align	4
.Lscalar_key:
	movq	(%r13), %r11		/* key            */
	xorq	%r9, %r9		/* lo = 0         */
	movq	%r15, %r10		/* hi = n         */
	movq	%rbp, %r8		/* level counter  */

.Lscalar_level:
	movq	%r10, %rax
	subq	%r9, %rax		/* hi - lo        */
	shrq	$1, %rax
	leaq	(%r9,%rax), %rcx	/* mid            */
	movq	(%rbx,%rcx,8), %rdx	/* v = sorted[mid]*/
	leaq	1(%rcx), %rdi		/* mid + 1        */
	cmpq	%r11, %rdx		/* v - key        */
	cmovl	%rdi, %r9		/* if (v < key) lo = mid + 1 */
	cmovge	%rcx, %r10		/* else          hi = mid    */
	decq	%r8
	jnz	.Lscalar_level

	movq	%r9, (%r14)		/* result = lo    */
	addq	$8, %r13
	addq	$8, %r14
	decq	%r12
	jnz	.Lscalar_key

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
