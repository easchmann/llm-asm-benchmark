/* ---- dot -------------------------------------------------------------
   double dot(long n, const double *x, const double *y);

   System V AMD64 ABI:  rdi = n, rsi = x, rdx = y, result in xmm0.
   GNU assembler, AT&T syntax.  AVX (256-bit), no AVX-512, no calls,
   no stack usage, no callee-saved registers touched.

   Loop A : 16 doubles / iter  (4 unrolled blocks of 4, 4 ymm accumulators)
   Loop B :  4 doubles / iter  (leftover blocks of 4)
   Loop C :  1 double  / iter  (scalar tail, only normal loads -> never
                                reads past the end of the arrays)
   --------------------------------------------------------------------- */

	.text
	.globl	dot
	.type	dot, @function
	.p2align 4
dot:
	/* rdi = n, rsi = x, rdx = y ------------------------------------- */
	movq	%rdi, %r10
	movq	%rdi, %rcx
	andq	$-16, %r10		/* r10 = n16 = n & ~15 (elements for loop A) */
	andq	$3,   %rcx		/* rcx = r   = n & 3   (scalar tail count)   */
	andq	$-4,  %rdi		/* rdi = n4  = n & ~3  (elements for A + B)   */
	leaq	(%rsi,%r10,8), %r8	/* r8  = x + 8*n16 : end of loop A            */
	leaq	(%rsi,%rdi,8), %r9	/* r9  = x + 8*n4  : end of loop B            */
	/* x and y advance in lockstep, so one end pointer per loop is enough.
	   rdi is now disposable.                                            */

	/* zero the four 256-bit accumulators and the scalar tail sum      */
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator lanes  0..3            */
	vxorpd	%ymm1, %ymm1, %ymm1	/*                  4..7              */
	vxorpd	%ymm2, %ymm2, %ymm2	/*                  8..11             */
	vxorpd	%ymm3, %ymm3, %ymm3	/*                 12..15             */
	vxorpd	%xmm9, %xmm9, %xmm9	/* scalar tail sum (low 64 bits used) */

	.p2align 4
.LloopA:
	cmpq	%r8, %rsi
	je	.LafterA

	/* block 0 */
	vmovupd	0(%rsi), %ymm4
	vmovupd	0(%rdx), %ymm8
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	/* block 1 */
	vmovupd	32(%rsi), %ymm5
	vmovupd	32(%rdx), %ymm8
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	/* block 2 */
	vmovupd	64(%rsi), %ymm6
	vmovupd	64(%rdx), %ymm8
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	/* block 3 */
	vmovupd	96(%rsi), %ymm7
	vmovupd	96(%rdx), %ymm8
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	jmp	.LloopA

	.p2align 4
	/* ---- leftover blocks of 4 (0..3 of them) ---------------------- */
.LafterA:
.LloopB:
	cmpq	%r9, %rsi
	je	.LafterB

	vmovupd	0(%rsi), %ymm4
	vmovupd	0(%rdx), %ymm8
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$32, %rsi
	addq	$32, %rdx
	jmp	.LloopB

	/* ---- scalar tail (0..3 elements) ----------------------------- */
.LafterB:
	testq	%rcx, %rcx
	jz	.Lreduce
	.p2align 4
.LloopC:
	vmovsd	0(%rsi), %xmm4
	vmovsd	0(%rdx), %xmm8
	vmulsd	%xmm8, %xmm4, %xmm4	/* product == x[i]*y[i]              */
	vaddsd	%xmm4, %xmm9, %xmm9	/* tail sum += product               */
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.LloopC

	/* ---- horizontal reduction, result in xmm0 -------------------- */
.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	/* lane-wise sum of 4 accumulators   */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* 2 lanes left                      */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* xmm1[0] = high double             */
	vaddsd	%xmm1, %xmm0, %xmm0	/* single double                     */
	vaddsd	%xmm9, %xmm0, %xmm0	/* + scalar tail sum                 */
	vzeroupper
	ret

	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
