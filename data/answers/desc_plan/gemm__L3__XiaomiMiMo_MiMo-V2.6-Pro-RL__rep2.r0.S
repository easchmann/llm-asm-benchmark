/* ------------------------------------------------------------------
 * gemm:
 *      C = beta * C + alpha * (A * B)
 *
 *   A : ni x nk        B : nk x nj        C : ni x nj
 *   all row-major, elements are double (8 bytes), no aliasing.
 *   C is both input and output.  ni, nj, nk >= 1.
 *
 *   GNU as, AT&T syntax, x86-64 System V, AVX/AVX2 only (no AVX-512).
 *
 * Working order (identical to reference BLAS dgemm):
 *
 *      for i = 0..ni-1:
 *          for j = 0..nj-1:  C[i][j] *= beta
 *          for k = 0..nk-1:
 *              a = alpha * A[i][k]
 *              for j = 0..nj-1:  C[i][j] += a * B[k][j]
 *
 *   Register map (after the setup):
 *     rsi = S  = 8*nj      (row stride of B and C)
 *     r11 = SV = S & ~31   (byte length of the 4-wide part of a row)
 *     r10 = nv = nj/4      (number of AVX chunks per row)
 *     rdx = nk
 *     xmm6 = alpha, ymm7 = beta broadcast (xmm7[0] = scalar beta)
 *     r8  = 0 -> beta must be applied, 1 -> beta is exactly 1.0
 *     rbx = B[0][0], r12 = &C[i][0], r13 = &B[k][0], r14 = &A[i][k]
 *     r15 = i counter, rdi = k counter, rax/rcx = loop scratch
 * ------------------------------------------------------------------
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* --- permanent homes of the pointer arguments ---------------- */
	movq	%rcx, %r12		/* r12 = crow  = C                   */
	movq	%r8,  %r14		/* r14 = ap    = A                   */
	movq	%r9,  %rbx		/* rbx = Bbase = B                   */
	movq	%rdi, %r15		/* r15 = i counter = ni              */

	/* --- strides ------------------------------------------------ */
	shlq	$3, %rsi		/* rsi = S = 8*nj (bytes per row)    */
	movq	%rsi, %r11
	andq	$-32, %r11		/* r11 = SV = S & ~31                */
	movq	%rsi, %r10
	shrq	$5, %r10		/* r10 = nv = nj/4  AVX chunks / row */

	/* --- scalars ------------------------------------------------ */
	vmovapd	%xmm0, %xmm6		/* xmm6 = alpha                      */
	movq	%xmm1, %rax		/* rax  = bit pattern of beta        */
	vbroadcastsd %xmm1, %ymm7	/* ymm7 = beta (xmm7[0] = beta)      */

	/* beta == 1.0 (exact) -> skip the scaling pass altogether      */
	movabsq	$0x3FF0000000000000, %rcx
	xorl	%r8d, %r8d		/* r8 = 0 : beta pass is required    */
	cmpq	%rcx, %rax
	jne	.Lbeta_live
	movl	$1, %r8d		/* r8 = 1 : beta is 1.0, skip pass   */
.Lbeta_live:

	testq	%r15, %r15
	jz	.Ldone

	/* ================= outer loop over i ======================== */
.Li_loop:

	/* --- pass A : C[i][*] *= beta ------------------------------- */
	testl	%r8d, %r8d
	jnz	.Lbeta_done

	movq	%r10, %rax		/* nv AVX chunks (4 doubles)         */
	testq	%rax, %rax
	jz	.Lbeta_avx_done
	xorl	%ecx, %ecx
.Lbeta_avx:
	vmovupd	(%r12,%rcx), %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%rcx)
	addq	$32, %rcx
	decq	%rax
	jnz	.Lbeta_avx
.Lbeta_avx_done:

	testq	$16, %rsi		/* nj & 3 >= 2  ->  2 doubles tail   */
	jz	.Lbeta_sse_done
	vmovupd	(%r12,%r11), %xmm0
	vmulpd	%xmm7, %xmm0, %xmm0
	vmovupd	%xmm0, (%r12,%r11)
.Lbeta_sse_done:

	testq	$8, %rsi		/* nj odd       ->  1 double  tail   */
	jz	.Lbeta_done
	vmulsd	-8(%r12,%rsi), %xmm7, %xmm0
	vmovsd	%xmm0, -8(%r12,%rsi)
.Lbeta_done:

	/* --- inner loop over k ------------------------------------- */
	movq	%rbx, %r13		/* brow = &B[0][0]                   */
	movq	%rdx, %rdi		/* k counter = nk                    */

.Lk_loop:
	vmulsd	(%r14), %xmm6, %xmm4	/* a = alpha * A[i][k]             */
	vbroadcastsd %xmm4, %ymm4	/* ymm4 = a (xmm4[0] = a)          */

	/* AVX part, 8 columns (2 x 4 doubles) per iteration           */
	movq	%r10, %rax
	xorl	%ecx, %ecx
	cmpq	$2, %rax
	jb	.Lk_avx1
.Lk_avx2:
	vmovupd	(%r12,%rcx), %ymm0
	vmovupd	32(%r12,%rcx), %ymm2
	vmovupd	(%r13,%rcx), %ymm1
	vmovupd	32(%r13,%rcx), %ymm3
	vmulpd	%ymm4, %ymm1, %ymm1
	vmulpd	%ymm4, %ymm3, %ymm3
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm0, (%r12,%rcx)
	vmovupd	%ymm2, 32(%r12,%rcx)
	addq	$64, %rcx
	subq	$2, %rax
	cmpq	$2, %rax
	jae	.Lk_avx2
.Lk_avx1:
	testq	%rax, %rax		/* one left-over 4-wide chunk?      */
	jz	.Lk_avx_done
	vmovupd	(%r12,%rcx), %ymm0
	vmovupd	(%r13,%rcx), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%rcx)
.Lk_avx_done:

	testq	$16, %rsi		/* 2-double tail at SV              */
	jz	.Lk_sse_done
	vmovupd	(%r12,%r11), %xmm0
	vmovupd	(%r13,%r11), %xmm1
	vmulpd	%xmm4, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vmovupd	%xmm0, (%r12,%r11)
.Lk_sse_done:

	testq	$8, %rsi		/* 1-double tail at S-8             */
	jz	.Lk_scalar_done
	vmulsd	-8(%r13,%rsi), %xmm4, %xmm1
	vaddsd	-8(%r12,%rsi), %xmm1, %xmm0
	vmovsd	%xmm0, -8(%r12,%rsi)
.Lk_scalar_done:

	addq	%rsi, %r13		/* brow += S  (next row of B)       */
	addq	$8, %r14		/* ap   += 8  (next element of A)   */
	decq	%rdi
	jnz	.Lk_loop

	addq	%rsi, %r12		/* crow += S  (next row of C)       */
	decq	%r15
	jnz	.Li_loop

	/* ================= epilogue ================================= */
.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm
