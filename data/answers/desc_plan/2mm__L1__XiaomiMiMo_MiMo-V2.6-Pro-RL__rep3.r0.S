	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* ------------------------------------------------------------------
	   System V entry:
	     rdi = ni, rsi = nj, rdx = nk, rcx = nl
	     xmm0 = alpha, xmm1 = beta
	     r8 = tmp, r9 = A
	     8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
	   ------------------------------------------------------------------ */
	movq	8(%rsp), %rax			/* B   */
	movq	16(%rsp), %r10			/* C   */
	movq	24(%rsp), %r11			/* D   */

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %r12			/* ni */
	movq	%rsi, %r13			/* nj */
	movq	%rdx, %r14			/* nk */
	movq	%rcx, %r15			/* nl */
	movq	%r10, %rsi			/* C  (rsi is free now) */
	movq	%r11, %rdi			/* D  (rdi is free now) */
	movq	%rax, %rbx			/* B  */
	movq	%r9,  %r10			/* A  row pointer   */
	movq	%r8,  %rbp			/* tmp base         */
	movq	%rsi, %r8			/* C  */
	movq	%rdi, %r9			/* D  */

	vbroadcastsd	%xmm0, %ymm15		/* alpha in all lanes */
	vbroadcastsd	%xmm1, %ymm14		/* beta  in all lanes */

	/* ==================================================================
	   Phase 1:  tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
	   ================================================================== */
	movq	%rbp, %r11			/* r11 = &tmp[i][0] */
	xorl	%edi, %edi			/* i = 0 */

.Lp1_i:
	xorl	%esi, %esi			/* jl = 0 */
.Lp1_j:
	leaq	8(%rsi), %rax
	cmpq	%r13, %rax			/* jl + 8 <= nj ? */
	ja	.Lp1_tail

	/* ---- 8 columns per iteration ---- */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	movq	%r10, %rcx			/* pA = &A[i][0]  */
	leaq	(%rbx,%rsi,8), %rax		/* pB = &B[0][jl] */
	movq	%r14, %rdx			/* k  = nk        */
.Lp1_k:
	vbroadcastsd	(%rcx), %ymm2		/* A[i][k]          */
	vmovupd	(%rax), %ymm3			/* B[k][jl..jl+3]   */
	vmovupd	32(%rax), %ymm4			/* B[k][jl+4..jl+7] */
	leaq	(%rax,%r13,8), %rax		/* next row of B (nj*8) */
	addq	$8, %rcx
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	decq	%rdx
	jnz	.Lp1_k
	vmulpd	%ymm15, %ymm0, %ymm0		/* * alpha */
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%r11,%rsi,8)
	vmovupd	%ymm1, 32(%r11,%rsi,8)
	addq	$8, %rsi
	jmp	.Lp1_j

	/* ---- remainder 0..7 columns: 4 + 2 + 1 ---- */
.Lp1_tail:
	movq	%r13, %rax
	subq	%rsi, %rax			/* rem = nj - jl */
	cmpq	$4, %rax
	jb	.Lp1_t2

	/* 4 columns */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %rcx
	leaq	(%rbx,%rsi,8), %rax
	movq	%r14, %rdx
.Lp1_t4k:
	vbroadcastsd	(%rcx), %ymm2
	vmovupd	(%rax), %ymm3
	leaq	(%rax,%r13,8), %rax
	addq	$8, %rcx
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	decq	%rdx
	jnz	.Lp1_t4k
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rsi,8)
	addq	$4, %rsi

.Lp1_t2:
	movq	%r13, %rax
	subq	%rsi, %rax
	cmpq	$2, %rax
	jb	.Lp1_t1

	/* 2 columns */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %rcx
	leaq	(%rbx,%rsi,8), %rax
	movq	%r14, %rdx
.Lp1_t2k:
	vmovddup	(%rcx), %xmm2		/* [a a]   */
	vmovupd	(%rax), %xmm3
	leaq	(%rax,%r13,8), %rax
	addq	$8, %rcx
	vmulpd	%xmm2, %xmm3, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0
	decq	%rdx
	jnz	.Lp1_t2k
	vmulpd	%ymm15, %ymm0, %ymm0		/* ymm0 upper halves are 0 */
	vmovupd	%xmm0, (%r11,%rsi,8)
	addq	$2, %rsi

.Lp1_t1:
	movq	%r13, %rax
	subq	%rsi, %rax
	testq	%rax, %rax
	jz	.Lp1_next_i

	/* 1 column */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r10, %rcx
	leaq	(%rbx,%rsi,8), %rax
	movq	%r14, %rdx
.Lp1_t1k:
	vmovsd	(%rcx), %xmm2
	vmovsd	(%rax), %xmm3
	leaq	(%rax,%r13,8), %rax
	addq	$8, %rcx
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	decq	%rdx
	jnz	.Lp1_t1k
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovsd	%xmm0, (%r11,%rsi,8)

.Lp1_next_i:
	leaq	(%r10,%r14,8), %r10		/* A row   += nk*8 */
	leaq	(%r11,%r13,8), %r11		/* tmp row += nj*8 */
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lp1_i

	/* ==================================================================
	   Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
	   ================================================================== */
	movq	%rbp, %r10			/* r10 = &tmp[i][0] */
	movq	%r9,  %r11			/* r11 = &D[i][0]   */
	xorl	%edi, %edi			/* i = 0 */

.Lp2_i:
	xorl	%esi, %esi			/* jl = 0 */
.Lp2_j:
	leaq	8(%rsi), %rax
	cmpq	%r15, %rax			/* jl + 8 <= nl ? */
	ja	.Lp2_tail

	/* ---- 8 columns per iteration ---- */
	vmovupd	(%r11,%rsi,8), %ymm0		/* beta * D[i][jl..] */
	vmovupd	32(%r11,%rsi,8), %ymm1
	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	movq	%r10, %rcx			/* pT = &tmp[i][0] */
	leaq	(%r8,%rsi,8), %rax		/* pC = &C[0][jl]  */
	movq	%r13, %rdx			/* k = nj          */
.Lp2_k:
	vbroadcastsd	(%rcx), %ymm2		/* tmp[i][k]        */
	vmovupd	(%rax), %ymm3			/* C[k][jl..jl+3]   */
	vmovupd	32(%rax), %ymm4			/* C[k][jl+4..jl+7] */
	leaq	(%rax,%r15,8), %rax		/* next row of C (nl*8) */
	addq	$8, %rcx
	vmulpd	%ymm2, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	decq	%rdx
	jnz	.Lp2_k
	vmovupd	%ymm0, (%r11,%rsi,8)
	vmovupd	%ymm1, 32(%r11,%rsi,8)
	addq	$8, %rsi
	jmp	.Lp2_j

	/* ---- remainder 0..7 columns: 4 + 2 + 1 ---- */
.Lp2_tail:
	movq	%r15, %rax
	subq	%rsi, %rax			/* rem = nl - jl */
	cmpq	$4, %rax
	jb	.Lp2_t2

	/* 4 columns */
	vmovupd	(%r11,%rsi,8), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	movq	%r10, %rcx
	leaq	(%r8,%rsi,8), %rax
	movq	%r13, %rdx
.Lp2_t4k:
	vbroadcastsd	(%rcx), %ymm2
	vmovupd	(%rax), %ymm3
	leaq	(%rax,%r15,8), %rax
	addq	$8, %rcx
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	decq	%rdx
	jnz	.Lp2_t4k
	vmovupd	%ymm0, (%r11,%rsi,8)
	addq	$4, %rsi

.Lp2_t2:
	movq	%r15, %rax
	subq	%rsi, %rax
	cmpq	$2, %rax
	jb	.Lp2_t1

	/* 2 columns */
	vmovupd	(%r11,%rsi,8), %xmm0		/* zeroes upper half of ymm0 */
	vmulpd	%ymm14, %ymm0, %ymm0
	movq	%r10, %rcx
	leaq	(%r8,%rsi,8), %rax
	movq	%r13, %rdx
.Lp2_t2k:
	vmovddup	(%rcx), %xmm2
	vmovupd	(%rax), %xmm3
	leaq	(%rax,%r15,8), %rax
	addq	$8, %rcx
	vmulpd	%xmm2, %xmm3, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0
	decq	%rdx
	jnz	.Lp2_t2k
	vmovupd	%xmm0, (%r11,%rsi,8)
	addq	$2, %rsi

.Lp2_t1:
	movq	%r15, %rax
	subq	%rsi, %rax
	testq	%rax, %rax
	jz	.Lp2_next_i

	/* 1 column */
	vxorpd	%ymm0, %ymm0, %ymm0
	vmovsd	(%r11,%rsi,8), %xmm0
	vmulpd	%ymm14, %ymm0, %ymm0
	movq	%r10, %rcx
	leaq	(%r8,%rsi,8), %rax
	movq	%r13, %rdx
.Lp2_t1k:
	vmovsd	(%rcx), %xmm2
	vmovsd	(%rax), %xmm3
	leaq	(%rax,%r15,8), %rax
	addq	$8, %rcx
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	decq	%rdx
	jnz	.Lp2_t1k
	vmovsd	%xmm0, (%r11,%rsi,8)

.Lp2_next_i:
	leaq	(%r10,%r13,8), %r10		/* tmp row += nj*8 */
	leaq	(%r11,%r15,8), %r11		/* D row   += nl*8 */
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lp2_i

	/* ---------------- epilogue ---------------- */
	vzeroupper
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
