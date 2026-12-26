/*
 * gemm:  C = alpha * A * B + beta * C
 *
 *   A : ni x nk   B : nk x nj   C : ni x nj   (all row-major)
 *
 * x86-64, Linux, System V ABI, AVX/AVX2 (no AVX-512), GNU as, AT&T syntax.
 *
 * Register usage
 *   rdi  : rows remaining (ni countdown)
 *   rdx  : nk
 *   rcx  : cursor into C (walks a whole row, lands on the next row)
 *   r9   : base of B (never changed)
 *   r13  : cursor into B for the current column block: &B[0][col]
 *   rbx  : &A[i][0]
 *   r15  : nj  (row stride of B and of C)
 *   r12  : nj/8  (number of 8-wide column blocks)
 *   ebp  : 1 if beta != 0  -> C must be loaded;  0 -> C is overwritten
 *   ymm15: alpha in all lanes, ymm14: beta in all lanes
 *   r8/r10/r11 : scratch
 *
 * Each element of C is accumulated in k-order alone (one accumulator per
 * output lane), so results match a naive scalar loop bit for bit (up to
 * the ordering of alpha*sum + beta*C).
 */

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r15
	subq	$16, %rsp		/* 40+16 bytes -> rsp stays 16-aligned */

	/* rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
	   rcx=C   r8=A    r9=B                                   */
	vmovsd		%xmm0, (%rsp)
	vmovsd		%xmm1, 8(%rsp)
	vbroadcastsd	(%rsp), %ymm15		/* alpha */
	vbroadcastsd	8(%rsp), %ymm14		/* beta  */

	/* ebp = 1 -> beta != 0 (C must be read)
	   ebp = 0 -> beta is +/-0.0, C is simply overwritten      */
	vxorpd		%xmm2, %xmm2, %xmm2
	vcomisd		%xmm2, %xmm1		/* compare beta with 0 */
	sete		%al			/* ZF: equal or unordered */
	setnp		%bl			/* PF: operands were ordered */
	andb		%bl, %al		/* 1 iff beta == 0 */
	xorb		$1, %al
	movzbl		%al, %ebp

	movq		%r8, %rbx		/* rbx = &A[i][0] */
	movq		%rsi, %r15		/* r15 = nj        */
	movq		%rsi, %r12
	shrq		$3, %r12		/* r12 = nj/8      */

	/*----------------------------------------------------------------*/
.Lrow:
	movq		%r9, %r13		/* B cursor starts at column 0 */
	movq		%r12, %rsi
	testq		%rsi, %rsi
	je		.Ltail4

	/* ---- 8 columns at a time (two ymm accumulators) ------------- */
.Lj8:
	movq		%rbx, %r8		/* &A(i,0)            */
	movq		%r13, %r10		/* &B(0,col..col+7)   */
	movq		%rdx, %r11		/* k counter = nk     */
	vxorpd		%ymm0, %ymm0, %ymm0	/* acc0 */
	vxorpd		%ymm1, %ymm1, %ymm1	/* acc1 */
.Lk8:
	vbroadcastsd	(%r8), %ymm2		/* A(i,k)             */
	vmovupd		(%r10), %ymm3		/* B(k, col .. col+3)   */
	vmovupd		32(%r10), %ymm4		/* B(k, col+4 .. col+7) */
	vmulpd		%ymm3, %ymm2, %ymm5
	vaddpd		%ymm5, %ymm0, %ymm0
	vmulpd		%ymm4, %ymm2, %ymm5
	vaddpd		%ymm5, %ymm1, %ymm1
	addq		$8, %r8			/* next k of A */
	leaq		(%r10,%r15,8), %r10	/* next row of B */
	decq		%r11
	jnz		.Lk8

	vmulpd		%ymm15, %ymm0, %ymm3
	vmulpd		%ymm15, %ymm1, %ymm4
	testl		%ebp, %ebp
	je		.Lw8_nc
	vmovupd		(%rcx), %ymm5
	vmulpd		%ymm14, %ymm5, %ymm5
	vaddpd		%ymm5, %ymm3, %ymm3
	vmovupd		32(%rcx), %ymm5
	vmulpd		%ymm14, %ymm5, %ymm5
	vaddpd		%ymm5, %ymm4, %ymm4
.Lw8_nc:
	vmovupd		%ymm3, (%rcx)
	vmovupd		%ymm4, 32(%rcx)
	addq		$64, %rcx
	addq		$64, %r13		/* 8 more columns of B */
	decq		%rsi
	jnz		.Lj8

	/* ---- remaining columns: 4, then 2, then 1 ------------------- */
.Ltail4:
	testl		$4, %r15d
	je		.Ltail2

	movq		%rbx, %r8
	movq		%r13, %r10
	movq		%rdx, %r11
	vxorpd		%ymm0, %ymm0, %ymm0
.Lk4:
	vbroadcastsd	(%r8), %ymm2
	vmovupd		(%r10), %ymm3
	vmulpd		%ymm3, %ymm2, %ymm3
	vaddpd		%ymm3, %ymm0, %ymm0
	addq		$8, %r8
	leaq		(%r10,%r15,8), %r10
	decq		%r11
	jnz		.Lk4

	vmulpd		%ymm15, %ymm0, %ymm0
	testl		%ebp, %ebp
	je		.Lw4_nc
	vmovupd		(%rcx), %ymm3
	vmulpd		%ymm14, %ymm3, %ymm3
	vaddpd		%ymm3, %ymm0, %ymm0
.Lw4_nc:
	vmovupd		%ymm0, (%rcx)
	addq		$32, %rcx
	addq		$32, %r13		/* 4 more columns of B */

.Ltail2:
	testl		$2, %r15d
	je		.Ltail1

	movq		%rbx, %r8
	movq		%r13, %r10
	movq		%rdx, %r11
	vxorpd		%xmm0, %xmm0, %xmm0
.Lk2:
	vmovsd		(%r8), %xmm2
	vunpcklpd	%xmm2, %xmm2, %xmm2	/* duplicate to both lanes */
	vmovupd		(%r10), %xmm3		/* B(k, col .. col+1) */
	vmulpd		%xmm3, %xmm2, %xmm3
	vaddpd		%xmm3, %xmm0, %xmm0
	addq		$8, %r8
	leaq		(%r10,%r15,8), %r10
	decq		%r11
	jnz		.Lk2

	vmulpd		%xmm15, %xmm0, %xmm0
	testl		%ebp, %ebp
	je		.Lw2_nc
	vmovupd		(%rcx), %xmm3
	vmulpd		%xmm14, %xmm3, %xmm3
	vaddpd		%xmm3, %xmm0, %xmm0
.Lw2_nc:
	vmovupd		%xmm0, (%rcx)
	addq		$16, %rcx
	addq		$16, %r13		/* 2 more columns of B */

.Ltail1:
	testl		$1, %r15d
	je		.Lnext

	movq		%rbx, %r8
	movq		%r13, %r10
	movq		%rdx, %r11
	vxorpd		%xmm0, %xmm0, %xmm0
.Lk1:
	vmovsd		(%r8), %xmm2
	vmovsd		(%r10), %xmm3
	vmulsd		%xmm3, %xmm2, %xmm3
	vaddsd		%xmm3, %xmm0, %xmm0
	addq		$8, %r8
	leaq		(%r10,%r15,8), %r10
	decq		%r11
	jnz		.Lk1

	vmulsd		%xmm15, %xmm0, %xmm0
	testl		%ebp, %ebp
	je		.Lw1_nc
	vmovsd		(%rcx), %xmm3
	vmulsd		%xmm14, %xmm3, %xmm3
	vaddsd		%xmm3, %xmm0, %xmm0
.Lw1_nc:
	vmovsd		%xmm0, (%rcx)
	addq		$8, %rcx

	/* ---- next row ---------------------------------------------- */
.Lnext:
	leaq		(%rbx,%rdx,8), %rbx	/* A += nk */
	decq		%rdi			/* rows left */
	jnz		.Lrow

	vzeroupper
	addq		$16, %rsp
	popq		%r15
	popq		%r13
	popq		%r12
	popq		%rbp
	popq		%rbx
	ret

	.size	gemm, .-gemm

	.section .note.GNU-stack,"",@progbits
