/* mm2: D = beta*D + (alpha*A*B)*C   (via tmp = alpha*A*B)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * x86-64 SysV, AT&T syntax, AVX/AVX2 (no FMA -> bit-identical rounding
 * to the scalar reference loop ordering).
 */

	.text

/* ---------------------------------------------------------------
 * Inner j-loops.
 *
 * Register contract:
 *   %r11 = destination row pointer
 *   %r12..%r15 = source row pointers (k, k+1, k+2, k+3)
 *   %ymm8..%ymm11 = broadcast scalars for those k's
 *   %rcx = n (number of elements in the row)
 *   %rax = j index (set up here), %rdx = scratch
 * --------------------------------------------------------------- */

/* dst[j] += s0*s0row[j] + s1*s1row[j] + s2*s2row[j] + s3*s3row[j]
 * (accumulated strictly in k order) */
.macro JK4
	xorq	%rax, %rax
	movq	%rcx, %rdx
	subq	$16, %rdx
	js	2f
1:
	vmovupd	  0(%r11,%rax,8), %ymm0
	vmovupd	 32(%r11,%rax,8), %ymm1
	vmovupd	 64(%r11,%rax,8), %ymm2
	vmovupd	 96(%r11,%rax,8), %ymm3

	vmulpd	  0(%r12,%rax,8), %ymm8, %ymm4
	vmulpd	 32(%r12,%rax,8), %ymm8, %ymm5
	vmulpd	 64(%r12,%rax,8), %ymm8, %ymm6
	vmulpd	 96(%r12,%rax,8), %ymm8, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	vmulpd	  0(%r13,%rax,8), %ymm9, %ymm4
	vmulpd	 32(%r13,%rax,8), %ymm9, %ymm5
	vmulpd	 64(%r13,%rax,8), %ymm9, %ymm6
	vmulpd	 96(%r13,%rax,8), %ymm9, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	vmulpd	  0(%r14,%rax,8), %ymm10, %ymm4
	vmulpd	 32(%r14,%rax,8), %ymm10, %ymm5
	vmulpd	 64(%r14,%rax,8), %ymm10, %ymm6
	vmulpd	 96(%r14,%rax,8), %ymm10, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	vmulpd	  0(%r15,%rax,8), %ymm11, %ymm4
	vmulpd	 32(%r15,%rax,8), %ymm11, %ymm5
	vmulpd	 64(%r15,%rax,8), %ymm11, %ymm6
	vmulpd	 96(%r15,%rax,8), %ymm11, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	vmovupd	%ymm0,   0(%r11,%rax,8)
	vmovupd	%ymm1,  32(%r11,%rax,8)
	vmovupd	%ymm2,  64(%r11,%rax,8)
	vmovupd	%ymm3,  96(%r11,%rax,8)

	addq	$16, %rax
	cmpq	%rax, %rdx
	jge	1b
2:
	movq	%rcx, %rdx
	subq	$4, %rdx
	cmpq	%rax, %rdx
	jl	4f
3:
	vmovupd	(%r11,%rax,8), %ymm0
	vmulpd	(%r12,%rax,8), %ymm8, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	(%r13,%rax,8), %ymm9, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	(%r14,%rax,8), %ymm10, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0
	vmulpd	(%r15,%rax,8), %ymm11, %ymm7
	vaddpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rax, %rdx
	jge	3b
4:
	cmpq	%rcx, %rax
	jge	6f
5:
	vmovsd	(%r11,%rax,8), %xmm0
	vmulsd	(%r12,%rax,8), %xmm8, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmulsd	(%r13,%rax,8), %xmm9, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	vmulsd	(%r14,%rax,8), %xmm10, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	vmulsd	(%r15,%rax,8), %xmm11, %xmm7
	vaddsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jl	5b
6:
.endm

/* dst[j] += s0*s0row[j] */
.macro JK1
	xorq	%rax, %rax
	movq	%rcx, %rdx
	subq	$8, %rdx
	js	2f
1:
	vmovupd	  0(%r11,%rax,8), %ymm0
	vmovupd	 32(%r11,%rax,8), %ymm1
	vmulpd	  0(%r12,%rax,8), %ymm8, %ymm4
	vmulpd	 32(%r12,%rax,8), %ymm8, %ymm5
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm0,   0(%r11,%rax,8)
	vmovupd	%ymm1,  32(%r11,%rax,8)
	addq	$8, %rax
	cmpq	%rax, %rdx
	jge	1b
2:
	movq	%rcx, %rdx
	subq	$4, %rdx
	cmpq	%rax, %rdx
	jl	4f
3:
	vmovupd	(%r11,%rax,8), %ymm0
	vmulpd	(%r12,%rax,8), %ymm8, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rax, %rdx
	jge	3b
4:
	cmpq	%rcx, %rax
	jge	6f
5:
	vmovsd	(%r11,%rax,8), %xmm0
	vmulsd	(%r12,%rax,8), %xmm8, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jl	5b
6:
.endm

/* dst row <- 0.0 */
.macro INIT_ZERO
	vxorpd	%xmm0, %xmm0, %xmm0
	xorq	%rax, %rax
	movq	%rcx, %rdx
	subq	$4, %rdx
	js	2f
1:	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rax, %rdx
	jge	1b
2:	cmpq	%rcx, %rax
	jge	4f
3:	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jl	3b
4:
.endm

/* dst row <- dst row * beta  (beta broadcast in %ymm13) */
.macro INIT_BETA
	xorq	%rax, %rax
	movq	%rcx, %rdx
	subq	$4, %rdx
	js	2f
1:	vmulpd	(%r11,%rax,8), %ymm13, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rax, %rdx
	jge	1b
2:	cmpq	%rcx, %rax
	jge	4f
3:	vmulsd	(%r11,%rax,8), %xmm13, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	cmpq	%rcx, %rax
	jl	3b
4:
.endm

/* ---------------------------------------------------------------
 * One "dst(ni x n) = init(dst) + srcmat(kc x n) scaled by a(ni x kc)"
 * phase, loop order i, k, j (identical FP operation order to the
 * reference i, j, k loops).
 * --------------------------------------------------------------- */
.macro PHASE tag, dstoff, srcoff, aoff, noff, koff, INIT, ALPHA
	movq	\noff(%rsp), %rcx		/* n            */
	movq	0(%rsp), %rbp			/* ni           */
	movq	\dstoff(%rsp), %r11		/* dst row      */
	movq	\aoff(%rsp), %rsi		/* scalar row   */
	movq	%rcx, %rdi
	shlq	$3, %rdi			/* n*8          */
.Li_\tag:
	.if \INIT
	INIT_BETA
	.else
	INIT_ZERO
	.endif
	movq	\koff(%rsp), %r8		/* k count      */
	movq	\srcoff(%rsp), %r9		/* src row 0    */
	movq	%rsi, %rbx			/* scalar ptr   */
	cmpq	$4, %r8
	jl	.Lk1_\tag
.Lk4_\tag:
	vbroadcastsd	 0(%rbx), %ymm8
	vbroadcastsd	 8(%rbx), %ymm9
	vbroadcastsd	16(%rbx), %ymm10
	vbroadcastsd	24(%rbx), %ymm11
	.if \ALPHA
	vmulpd	%ymm12, %ymm8, %ymm8
	vmulpd	%ymm12, %ymm9, %ymm9
	vmulpd	%ymm12, %ymm10, %ymm10
	vmulpd	%ymm12, %ymm11, %ymm11
	.endif
	movq	%r9, %r12
	leaq	(%r9,%rdi), %r13
	leaq	(%r13,%rdi), %r14
	leaq	(%r14,%rdi), %r15
	JK4
	leaq	(%r15,%rdi), %r9
	addq	$32, %rbx
	subq	$4, %r8
	cmpq	$4, %r8
	jge	.Lk4_\tag
.Lk1_\tag:
	testq	%r8, %r8
	jle	.Lkd_\tag
.Lk1l_\tag:
	vbroadcastsd	(%rbx), %ymm8
	.if \ALPHA
	vmulpd	%ymm12, %ymm8, %ymm8
	.endif
	movq	%r9, %r12
	JK1
	addq	%rdi, %r9
	addq	$8, %rbx
	decq	%r8
	jnz	.Lk1l_\tag
.Lkd_\tag:
	addq	%rdi, %r11			/* dst += n*8   */
	movq	\koff(%rsp), %rdx
	shlq	$3, %rdx
	addq	%rdx, %rsi			/* a += kc*8    */
	decq	%rbp
	jnz	.Li_\tag
.endm

/* ---------------------------------------------------------------
 * stack frame layout (relative to %rsp after prologue):
 *   0  ni    8  nj   16 nk   24 nl
 *  32  tmp  40  A    48 B    56 C    64 D
 *  72  alpha 80 beta
 * --------------------------------------------------------------- */

	.globl	mm2
	.type	mm2, @function
	.p2align 4
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	movq	%rdi,  0(%rsp)			/* ni  */
	movq	%rsi,  8(%rsp)			/* nj  */
	movq	%rdx, 16(%rsp)			/* nk  */
	movq	%rcx, 24(%rsp)			/* nl  */
	movq	%r8,  32(%rsp)			/* tmp */
	movq	%r9,  40(%rsp)			/* A   */
	movq	184(%rsp), %rax			/* B   */
	movq	%rax, 48(%rsp)
	movq	192(%rsp), %rax			/* C   */
	movq	%rax, 56(%rsp)
	movq	200(%rsp), %rax			/* D   */
	movq	%rax, 64(%rsp)
	vmovsd	%xmm0, 72(%rsp)			/* alpha */
	vmovsd	%xmm1, 80(%rsp)			/* beta  */

	vbroadcastsd	72(%rsp), %ymm12
	vbroadcastsd	80(%rsp), %ymm13

	/* phase 1: tmp(ni x nj) = alpha * A(ni x nk) * B(nk x nj) */
	PHASE P1, 32, 48, 40, 8, 16, 0, 1

	/* phase 2: D(ni x nl) = beta*D + tmp(ni x nj) * C(nj x nl) */
	PHASE P2, 64, 56, 32, 24, 8, 1, 0

	vzeroupper
	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
