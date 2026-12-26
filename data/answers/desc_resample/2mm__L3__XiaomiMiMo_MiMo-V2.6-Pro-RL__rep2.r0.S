/*
 * mm2: D = beta*D + (alpha*(A*B))*C
 *
 *   A: ni x nk      B: nk x nj      tmp: ni x nj (scratch)
 *   C: nj x nl      D: ni x nl
 *
 * All matrices are row-major.  The ABI arguments are
 *   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl,
 *   %xmm0 = alpha, %xmm1 = beta,
 *   %r8 = tmp, %r9 = A, 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D.
 *
 * Phase 1: tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)      (AVX2, 8-wide)
 * Phase 2: D(i,l)   = beta*D(i,l) + sum_j tmp(i,j)*C(j,l)
 *
 * Register map
 *   %rbx = ni      %rbp = nj      %r12 = nk      %r13 = nl
 *   %r14 = tmp base                %r15 = B (phase 1) / C (phase 2)
 *   %r11 = row stride of the 8*nj / 8*nl access
 *   %r9  = 4-wide limit (bytes), %r10 = 8-wide limit (bytes)
 *   %rax = current tmp row, %rdi = A row (phase 1) / D row (phase 2)
 *   %r8  = column byte offset, %rdx = k / j index, %rsi = row pointer of B / C
 *   %rcx = outer row counter
 *   %ymm14 = [alpha]*4, %ymm15 = [beta]*4
 */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp
	/* stack args moved: 88(%rsp)=B, 96(%rsp)=C, 104(%rsp)=D */

	movq	%rdi, %rbx		/* rbx = ni */
	movq	%rsi, %rbp		/* rbp = nj */
	movq	%rdx, %r12		/* r12 = nk */
	movq	%rcx, %r13		/* r13 = nl */
	movq	%r8,  %r14		/* r14 = tmp */
	movq	%r9,  %rdi		/* rdi = A row pointer */

	/* build 4-wide scalar constants */
	vmovddup	%xmm0, %xmm14
	vinsertf128	$1, %xmm14, %ymm14, %ymm14	/* ymm14 = alpha x4 */
	vmovddup	%xmm1, %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15	/* ymm15 = beta  x4 */

	/* ================= phase 1: tmp = alpha*(A*B) ================= */
	movq	%rbp, %r11
	salq	$3, %r11		/* r11 = 8*nj : B row stride / tmp row width */
	movq	%rbp, %r10
	andq	$-8, %r10
	salq	$3, %r10		/* r10 = 8*(nj & ~7) */
	movq	%rbp, %r9
	andq	$-4, %r9
	salq	$3, %r9			/* r9  = 8*(nj & ~3) */

	movq	88(%rsp), %r15		/* r15 = B */
	movq	%r14, %rax		/* tmp row pointer */
	movq	%rbx, %rcx		/* row counter */
	testq	%rcx, %rcx
	jz	.Lp1_done

.Lp1_row:
	xorq	%r8, %r8
	testq	%r10, %r10
	jz	.Lp1_j4

	/* ---- columns j = 0,8,16,...  (2 ymm accumulators) ---- */
.Lp1_j8:
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%rdx, %rdx		/* k = 0 */
	movq	%r15, %rsi		/* B row pointer */
.Lp1_k8:
	vbroadcastsd	(%rdi,%rdx,8), %ymm0		/* a = A(i,k) */
	vmovupd	(%rsi,%r8), %ymm1
	vmovupd	8(%rsi,%r8), %ymm11
	vmulpd	%ymm1, %ymm0, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmulpd	%ymm11, %ymm0, %ymm10
	vaddpd	%ymm10, %ymm3, %ymm3
	addq	%r11, %rsi
	addq	$1, %rdx
	cmpq	%r12, %rdx
	jb	.Lp1_k8
	vmulpd	%ymm14, %ymm2, %ymm2		/* * alpha */
	vmulpd	%ymm14, %ymm3, %ymm3
	vmovupd	%ymm2, (%rax,%r8)
	vmovupd	%ymm3, 8(%rax,%r8)
	addq	$64, %r8
	cmpq	%r10, %r8
	jb	.Lp1_j8

	/* ---- 4 columns left (one ymm accumulator) ---- */
.Lp1_j4:
	cmpq	%r9, %r8
	jae	.Lp1_sc
	vxorpd	%ymm2, %ymm2, %ymm2
	xorq	%rdx, %rdx
	movq	%r15, %rsi
.Lp1_k4:
	vbroadcastsd	(%rdi,%rdx,8), %ymm0
	vmovupd	(%rsi,%r8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	%r11, %rsi
	addq	$1, %rdx
	cmpq	%r12, %rdx
	jb	.Lp1_k4
	vmulpd	%ymm14, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax,%r8)
	addq	$32, %r8
	jmp	.Lp1_j4

	/* ---- 0..3 remaining columns: scalar tail ---- */
.Lp1_sc:
	cmpq	%r11, %r8
	jae	.Lp1_row_end
	xorq	%rdx, %rdx
	movq	%r15, %rsi
	vxorpd	%xmm2, %xmm2, %xmm2
.Lp1_k1:
	vmovsd	(%rdi,%rdx,8), %xmm0
	vmulsd	(%rsi,%r8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	addq	%r11, %rsi
	addq	$1, %rdx
	cmpq	%r12, %rdx
	jb	.Lp1_k1
	vmulsd	%xmm14, %xmm2, %xmm2		/* * alpha */
	vmovsd	%xmm2, (%rax,%r8)
	addq	$8, %r8
	jmp	.Lp1_sc

.Lp1_row_end:
	leaq	(%rdi,%r12,8), %rdi		/* next row of A */
	addq	%r11, %rax			/* next row of tmp */
	decq	%rcx
	jnz	.Lp1_row
.Lp1_done:

	/* ============ phase 2: D = beta*D + tmp*C ============ */
	movq	%r13, %r11
	salq	$3, %r11			/* r11 = 8*nl : C row stride / D row width */
	movq	%r13, %r10
	andq	$-8, %r10
	salq	$3, %r10			/* r10 = 8*(nl & ~7) */
	movq	%r13, %r9
	andq	$-4, %r9
	salq	$3, %r9				/* r9  = 8*(nl & ~3) */

	movq	96(%rsp), %r15			/* r15 = C */
	movq	%r14, %rax			/* tmp row pointer */
	movq	104(%rsp), %rdi			/* D row pointer */
	movq	%rbx, %rcx			/* row counter */
	testq	%rcx, %rcx
	jz	.Lp2_done

.Lp2_row:
	xorq	%r8, %r8
	testq	%r10, %r10
	jz	.Lp2_l4

	/* ---- columns l = 0,8,16,... ---- */
.Lp2_l8:
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	xorq	%rdx, %rdx			/* j = 0 */
	movq	%r15, %rsi			/* C row pointer */
.Lp2_j8:
	vbroadcastsd	(%rax,%rdx,8), %ymm0	/* t = tmp(i,j) */
	vmovupd	(%rsi,%r8), %ymm1
	vmovupd	8(%rsi,%r8), %ymm11
	vmulpd	%ymm1, %ymm0, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmulpd	%ymm11, %ymm0, %ymm10
	vaddpd	%ymm10, %ymm3, %ymm3
	addq	%r11, %rsi
	addq	$1, %rdx
	cmpq	%rbp, %rdx
	jb	.Lp2_j8
	/* D = beta*D + acc */
	vmovupd	(%rdi,%r8), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%r8)
	vmovupd	8(%rdi,%r8), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, 8(%rdi,%r8)
	addq	$64, %r8
	cmpq	%r10, %r8
	jb	.Lp2_l8

	/* ---- 4 columns left ---- */
.Lp2_l4:
	cmpq	%r9, %r8
	jae	.Lp2_sc
	vxorpd	%ymm2, %ymm2, %ymm2
	xorq	%rdx, %rdx
	movq	%r15, %rsi
.Lp2_j4:
	vbroadcastsd	(%rax,%rdx,8), %ymm0
	vmovupd	(%rsi,%r8), %ymm1
	vmulpd	%ymm1, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	addq	%r11, %rsi
	addq	$1, %rdx
	cmpq	%rbp, %rdx
	jb	.Lp2_j4
	vmovupd	(%rdi,%r8), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%r8)
	addq	$32, %r8
	jmp	.Lp2_l4

	/* ---- 0..3 remaining columns: scalar tail ---- */
.Lp2_sc:
	cmpq	%r11, %r8
	jae	.Lp2_row_end
	xorq	%rdx, %rdx
	movq	%r15, %rsi
	vxorpd	%xmm2, %xmm2, %xmm2
.Lp2_j1:
	vmovsd	(%rax,%rdx,8), %xmm0
	vmulsd	(%rsi,%r8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	addq	%r11, %rsi
	addq	$1, %rdx
	cmpq	%rbp, %rdx
	jb	.Lp2_j1
	vmovsd	(%rdi,%r8), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%r8)
	addq	$8, %r8
	jmp	.Lp2_sc

.Lp2_row_end:
	leaq	(%rax,%rbp,8), %rax		/* next row of tmp */
	leaq	(%rdi,%r13,8), %rdi		/* next row of D */
	decq	%rcx
	jnz	.Lp2_row

.Lp2_done:
	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
