/*  mm2:   tmp = alpha * (A*B)  ;   D = beta*D + (tmp*C)
 *
 *  A: ni x nk ,  B: nk x nj ,  tmp: ni x nj ,  C: nj x nl ,  D: ni x nl
 *  All matrices are row-major arrays of double.
 *
 *  System V AMD64 ABI:
 *    rdi = ni,  rsi = nj,  rdx = nk,  rcx = nl
 *    xmm0 = alpha,  xmm1 = beta
 *    r8 = tmp,  r9 = A,  8(%rsp) = B,  16(%rsp) = C,  24(%rsp) = D   (on entry)
 *
 *  Register map after the prologue (6 registers pushed = 48 bytes):
 *    r12 = ni,  r13 = nj,  r14 = nk,  r15 = nl,  rbx = tmp
 *    r10 = row index i,  r11 = row stride (nj*8 in phase 1, nl*8 in phase 2)
 *    rax = &tmp[i][0],  rcx = &A[i][0] (phase 1) / &D[i][0] (phase 2)
 *    rdx = column offset (j or l)
 *    rsi, rdi = running pointers,  rbp = inner k counter
 *    ymm3 = alpha (phase 1) / beta (phase 2) broadcast,  ymm0/ymm1 = accumulators
 *
 *  The accumulation over k is performed in ascending k order and the scalar
 *  factor (alpha) / (beta) is applied exactly as in the reference algorithm,
 *  so results are bit identical to the naive loop nest.
 */

	.text
	.p2align 4
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbx		/* 6 pushes -> B = 56(%rsp), C = 64(%rsp), D = 72(%rsp) */

	movq	%rdi, %r12		/* r12 = ni */
	movq	%rsi, %r13		/* r13 = nj */
	movq	%rdx, %r14		/* r14 = nk */
	movq	%rcx, %r15		/* r15 = nl */
	movq	%r8,  %rbx		/* rbx = tmp */

	/*--------------------- phase 1 : tmp = alpha * A * B ---------------------*/
	vbroadcastsd	%xmm0, %ymm3	/* ymm3 = alpha */
	movq	56(%rsp), %r8		/* r8 = B */
	leaq	(,%r13,8), %r11		/* r11 = nj * 8  (row stride of B and tmp) */
	xorq	%r10, %r10		/* i = 0 */

.L1_row:
	movq	%r13, %rax
	imulq	%r10, %rax
	leaq	(%rbx,%rax,8), %rax	/* rax = &tmp[i][0] */
	movq	%r14, %rcx
	imulq	%r10, %rcx
	leaq	(%r9,%rcx,8), %rcx	/* rcx = &A[i][0] */
	xorq	%rdx, %rdx		/* j = 0 */

.L1_blk:
	movq	%rdx, %rbp
	addq	$8, %rbp
	cmpq	%r13, %rbp
	jbe	.L1_w8
	movq	%rdx, %rbp
	addq	$4, %rbp
	cmpq	%r13, %rbp
	jbe	.L1_w4
	cmpq	%r13, %rdx
	jae	.L1_rowend

	/* ---- one column ---- */
	xorq	%rbp, %rbp
	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rcx, %rsi
	leaq	(%r8,%rdx,8), %rdi
.L1_s_k:
	vmovsd	(%rdi), %xmm4
	vmulsd	(%rsi), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi
	addq	%r11, %rdi
	addq	$1, %rbp
	cmpq	%r14, %rbp
	jb	.L1_s_k
	leaq	(%rax,%rdx,8), %rsi
	vmulsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$1, %rdx
	jmp	.L1_blk

	/* ---- 4 columns ---- */
.L1_w4:
	xorq	%rbp, %rbp
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rcx, %rsi
	leaq	(%r8,%rdx,8), %rdi
.L1_w4_k:
	vbroadcastsd	(%rsi), %ymm2
	vmovupd	(%rdi), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$8, %rsi
	addq	%r11, %rdi
	addq	$1, %rbp
	cmpq	%r14, %rbp
	jb	.L1_w4_k
	leaq	(%rax,%rdx,8), %rsi
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$4, %rdx
	jmp	.L1_blk

	/* ---- 8 columns ---- */
.L1_w8:
	xorq	%rbp, %rbp
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%rcx, %rsi
	leaq	(%r8,%rdx,8), %rdi
.L1_w8_k:
	vbroadcastsd	(%rsi), %ymm2
	vmovupd	(%rdi), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rdi), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$8, %rsi
	addq	%r11, %rdi
	addq	$1, %rbp
	cmpq	%r14, %rbp
	jb	.L1_w8_k
	leaq	(%rax,%rdx,8), %rsi
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%rsi)
	addq	$8, %rdx
	jmp	.L1_blk

.L1_rowend:
	addq	$1, %r10
	cmpq	%r12, %r10
	jb	.L1_row

	/*--------------------- phase 2 : D = beta*D + tmp*C ----------------------*/
	vbroadcastsd	%xmm1, %ymm3		/* ymm3 = beta */
	movq	64(%rsp), %r8			/* r8 = C */
	movq	72(%rsp), %r9			/* r9 = D */
	leaq	(,%r15,8), %r11			/* r11 = nl * 8 (row stride of C and D) */
	xorq	%r10, %r10			/* i = 0 */

.L2_row:
	movq	%r13, %rax
	imulq	%r10, %rax
	leaq	(%rbx,%rax,8), %rax		/* rax = &tmp[i][0] */
	movq	%r15, %rcx
	imulq	%r10, %rcx
	leaq	(%r9,%rcx,8), %rcx		/* rcx = &D[i][0] */
	xorq	%rdx, %rdx			/* l = 0 */

.L2_blk:
	movq	%rdx, %rbp
	addq	$8, %rbp
	cmpq	%r15, %rbp
	jbe	.L2_w8
	movq	%rdx, %rbp
	addq	$4, %rbp
	cmpq	%r15, %rbp
	jbe	.L2_w4
	cmpq	%r15, %rdx
	jae	.L2_rowend

	/* ---- one column ---- */
	xorq	%rbp, %rbp
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r8,%rdx,8), %rsi
	movq	%rax, %rdi
.L2_s_k:
	vmovsd	(%rdi), %xmm4
	vmulsd	(%rsi), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rdi
	addq	%r11, %rsi
	addq	$1, %rbp
	cmpq	%r13, %rbp
	jb	.L2_s_k
	leaq	(%rcx,%rdx,8), %rdi
	vmulsd	(%rdi), %xmm3, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$1, %rdx
	jmp	.L2_blk

	/* ---- 4 columns ---- */
.L2_w4:
	xorq	%rbp, %rbp
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r8,%rdx,8), %rsi
	movq	%rax, %rdi
.L2_w4_k:
	vbroadcastsd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$8, %rdi
	addq	%r11, %rsi
	addq	$1, %rbp
	cmpq	%r13, %rbp
	jb	.L2_w4_k
	leaq	(%rcx,%rdx,8), %rdi
	vmovupd	(%rdi), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$4, %rdx
	jmp	.L2_blk

	/* ---- 8 columns ---- */
.L2_w8:
	xorq	%rbp, %rbp
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	leaq	(%r8,%rdx,8), %rsi
	movq	%rax, %rdi
.L2_w8_k:
	vbroadcastsd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rsi), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	addq	$8, %rdi
	addq	%r11, %rsi
	addq	$1, %rbp
	cmpq	%r13, %rbp
	jb	.L2_w8_k
	leaq	(%rcx,%rdx,8), %rdi
	vmovupd	(%rdi), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	vmovupd	32(%rdi), %ymm5
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%rdi)
	addq	$8, %rdx
	jmp	.L2_blk

.L2_rowend:
	addq	$1, %r10
	cmpq	%r12, %r10
	jb	.L2_row

	vzeroupper
	popq	%rbx
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
