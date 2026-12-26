/*  mm2(long ni, long nj, long nk, long nl,
        double alpha, double beta,
        double *tmp, const double *A, const double *B, const double *C, double *D)

    Computes   D = alpha * A * B * C + beta * D
    with all matrices stored row major:
        A : ni x nk,  B : nk x nj,  C : nj x nl,  D : ni x nl,  tmp : ni x nj.
    tmp is scratch (its final contents are irrelevant).

    Two kernels:
        tmp = alpha * (A * B)      (accumulate over k, in increasing k)
        D   = tmp * C + beta * D   (accumulate over j, in increasing j)

    The contiguous row-major dimension (j for tmp/B, l for C/D) is vectorised
    with AVX (256 bit = 4 doubles), only vmulpd + vaddpd (no FMA), so that every
    output element is formed exactly as
        s = 0.0;  s += a*b;  s += a*b; ...   (increasing reduction index)
    which matches a plain unfused scalar reference.

    GNU assembler, AT&T syntax, x86-64 System V ABI.  No calls, no AVX-512.
*/

	.text
	.globl	mm2
	.type	mm2, @function
	.p2align	4, 0x90
mm2:
	/* Arguments on entry:
	   rdi=ni  rsi=nj  rdx=nk  rcx=nl
	   xmm0=alpha  xmm1=beta
	   r8=tmp  r9=A
	   [rsp+8]=B   [rsp+16]=C   [rsp+24]=D            */

	movq	8(%rsp), %rax			/* B */
	movq	16(%rsp), %r10			/* C */
	movq	24(%rsp), %r11			/* D */

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	subq	$56, %rsp

	vmovsd	%xmm0, 0(%rsp)			/* alpha  */
	vmovsd	%xmm1, 8(%rsp)			/* beta   */
	movq	%rax, 16(%rsp)			/* B      */
	movq	%r10, 24(%rsp)			/* C      */
	movq	%r11, 32(%rsp)			/* D      */

	vbroadcastsd	0(%rsp), %ymm8		/* alpha broadcast */
	vbroadcastsd	8(%rsp), %ymm9		/* beta  broadcast */

	/* ==================================================================
	   Phase 1:  tmp = alpha * (A * B)
	   tmp[i][j] = alpha * sum_k( A[i][k] * B[k][j] ), k increasing.
	   ================================================================== */
	movq	16(%rsp), %r12			/* r12 = B base (permanent) */
	movq	%r8, %r10			/* r10 = tmp row i          */
	xorl	%ebp, %ebp			/* i = 0                    */

.Lp1_i:
	movq	%r12, %r15			/* B column-block base      */
	movq	%r10, %rax			/* tmp column-block base    */

	movq	%rsi, %r13			/* number of 16-column blocks */
	shrq	$4, %r13
	testq	%r13, %r13
	jz	.Lp1_4start

	.p2align	4, 0x90
.Lp1_16:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%r15, %r11			/* pointer to B row k = 0 */
	xorl	%ebx, %ebx			/* k = 0                  */

	.p2align	4, 0x90
.Lp1_16k:
	vbroadcastsd	0(%r9,%rbx,8), %ymm4	/* A[i][k] */

	vmovupd	0(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	32(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	96(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	leaq	(%r11,%rsi,8), %r11		/* next B row (stride 8*nj) */
	incq	%rbx
	cmpq	%rdx, %rbx
	jl	.Lp1_16k

	vmulpd	%ymm8, %ymm0, %ymm0		/* * alpha */
	vmovupd	%ymm0, 0(%rax)
	vmulpd	%ymm8, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%rax)
	vmulpd	%ymm8, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%rax)
	vmulpd	%ymm8, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%rax)

	addq	$128, %r15			/* + 16 columns */
	addq	$128, %rax
	decq	%r13
	jnz	.Lp1_16

.Lp1_4start:
	movq	%rsi, %r14			/* number of 4-column blocks */
	andq	$15, %r14
	shrq	$2, %r14
	testq	%r14, %r14
	jz	.Lp1_tail

	.p2align	4, 0x90
.Lp1_4:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r15, %r11
	xorl	%ebx, %ebx

	.p2align	4, 0x90
.Lp1_4k:
	vbroadcastsd	0(%r9,%rbx,8), %ymm4
	vmovupd	0(%r11), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	leaq	(%r11,%rsi,8), %r11
	incq	%rbx
	cmpq	%rdx, %rbx
	jl	.Lp1_4k

	vmulpd	%ymm8, %ymm0, %ymm0
	vmovupd	%ymm0, 0(%rax)

	addq	$32, %r15			/* + 4 columns */
	addq	$32, %rax
	decq	%r14
	jnz	.Lp1_4

	/* scalar tail: r = nj & 3 columns (0..3) */
.Lp1_tail:
	movq	%rsi, %r14
	andq	$3, %r14
	testq	%r14, %r14
	jz	.Lp1_next

	movq	%r15, %r13			/* B base at first tail column */
	xorq	%r11, %r11			/* e = 0 */
	.p2align	4, 0x90
.Lp1_te:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r13, %r15			/* B row pointer, k = 0 */
	xorl	%ebx, %ebx			/* k = 0 */
.Lp1_tek:
	vmovsd	0(%r9,%rbx,8), %xmm3		/* A[i][k]            */
	vmulsd	0(%r15,%r11,8), %xmm3, %xmm4	/* * B[k][j0+e]       */
	vaddsd	%xmm4, %xmm0, %xmm0
	leaq	(%r15,%rsi,8), %r15		/* next B row         */
	incq	%rbx
	cmpq	%rdx, %rbx
	jl	.Lp1_tek

	vmulsd	0(%rsp), %xmm0, %xmm0		/* * alpha */
	vmovsd	%xmm0, 0(%rax,%r11,8)		/* tmp[i][j0+e] */
	incq	%r11
	cmpq	%r14, %r11
	jl	.Lp1_te

.Lp1_next:
	leaq	(%r9,%rdx,8), %r9		/* A row   += 8*nk */
	leaq	(%r10,%rsi,8), %r10		/* tmp row += 8*nj */
	incq	%rbp
	cmpq	%rdi, %rbp
	jl	.Lp1_i

	/* ==================================================================
	   Phase 2:  D = tmp * C + beta * D
	   D[i][l] = sum_j( tmp[i][j] * C[j][l] ) + beta * D[i][l],
	   j increasing.
	   ================================================================== */
	movq	24(%rsp), %r13			/* C base */
	movq	32(%rsp), %r14			/* D base */
	movq	%r8, %r10			/* tmp row i */
	movq	%r14, %rbx			/* D row i   */
	xorl	%ebp, %ebp			/* i = 0     */

.Lp2_i:
	movq	%r13, %r15			/* C column-block base */
	movq	%rbx, %rax			/* D column-block base */

	movq	%rcx, %r12			/* number of 16-column l blocks */
	shrq	$4, %r12
	testq	%r12, %r12
	jz	.Lp2_4start

	.p2align	4, 0x90
.Lp2_16:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%r15, %r9			/* C row pointer, j = 0 */
	xorl	%r11d, %r11d			/* j = 0                */

	.p2align	4, 0x90
.Lp2_16j:
	vbroadcastsd	0(%r10,%r11,8), %ymm4	/* tmp[i][j] */

	vmovupd	0(%r9), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	vmovupd	32(%r9), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%r9), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	96(%r9), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	leaq	(%r9,%rcx,8), %r9		/* next C row (stride 8*nl) */
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Lp2_16j

	vmovupd	0(%rax), %ymm5
	vmulpd	%ymm9, %ymm5, %ymm5		/* beta * D_old */
	vaddpd	%ymm0, %ymm5, %ymm5		/* + sum        */
	vmovupd	%ymm5, 0(%rax)

	vmovupd	32(%rax), %ymm5
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm1, %ymm5, %ymm5
	vmovupd	%ymm5, 32(%rax)

	vmovupd	64(%rax), %ymm5
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	%ymm5, 64(%rax)

	vmovupd	96(%rax), %ymm5
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, 96(%rax)

	addq	$128, %r15			/* + 16 columns */
	addq	$128, %rax
	decq	%r12
	jnz	.Lp2_16

.Lp2_4start:
	movq	%rcx, %rdx			/* number of 4-column l blocks */
	andq	$15, %rdx
	shrq	$2, %rdx
	testq	%rdx, %rdx
	jz	.Lp2_tail

	.p2align	4, 0x90
.Lp2_4:
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r15, %r9
	xorl	%r11d, %r11d

	.p2align	4, 0x90
.Lp2_4j:
	vbroadcastsd	0(%r10,%r11,8), %ymm4
	vmovupd	0(%r9), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	leaq	(%r9,%rcx,8), %r9
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Lp2_4j

	vmovupd	0(%rax), %ymm5
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm5
	vmovupd	%ymm5, 0(%rax)

	addq	$32, %r15			/* + 4 columns */
	addq	$32, %rax
	decq	%rdx
	jnz	.Lp2_4

	/* scalar tail: r = nl & 3 columns (0..3) */
.Lp2_tail:
	movq	%rcx, %rdx
	andq	$3, %rdx
	testq	%rdx, %rdx
	jz	.Lp2_next

	xorq	%r12, %r12			/* e = 0 */
	.p2align	4, 0x90
.Lp2_te:
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r15, %r9			/* C row pointer, j = 0 */
	xorq	%r11, %r11			/* j = 0                */
.Lp2_tej:
	vmovsd	0(%r10,%r11,8), %xmm3		/* tmp[i][j]       */
	vmulsd	0(%r9,%r12,8), %xmm3, %xmm4	/* * C[j][l0+e]    */
	vaddsd	%xmm4, %xmm0, %xmm0
	leaq	(%r9,%rcx,8), %r9		/* next C row      */
	incq	%r11
	cmpq	%rsi, %r11
	jl	.Lp2_tej

	vmovsd	0(%rax,%r12,8), %xmm4		/* D[i][l0+e]      */
	vmulsd	8(%rsp), %xmm4, %xmm4		/* * beta          */
	vaddsd	%xmm4, %xmm0, %xmm0		/* sum + beta*D    */
	vmovsd	%xmm0, 0(%rax,%r12,8)
	incq	%r12
	cmpq	%rdx, %r12
	jl	.Lp2_te

.Lp2_next:
	leaq	(%r10,%rsi,8), %r10		/* tmp row += 8*nj */
	leaq	(%rbx,%rcx,8), %rbx		/* D row   += 8*nl */
	incq	%rbp
	cmpq	%rdi, %rbp
	jl	.Lp2_i

	/* ---------------- epilogue ---------------- */
	vzeroupper
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
