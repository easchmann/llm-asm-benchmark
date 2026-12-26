/* mm2:      tmp = alpha * A*B          (ni x nk)*(nk x nj) -> ni x nj
 *           D   = beta*D + tmp*C       (ni x nj)*(nj x nl) -> ni x nl
 *   row-major, System V AMD64 ABI, x86-64, GNU assembler (AT&T).
 */
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* Save callee-saved registers:
	   after these 6 pushes:  56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = ni */
	movq	%rsi, %r13		/* r13 = nj */
	movq	%rdx, %r14		/* r14 = nk */
	movq	%rcx, %r15		/* r15 = nl */

	/* broadcast the two scalars (kept for the whole run) */
	vbroadcastsd	%xmm0, %ymm15		/* ymm15 = alpha */
	vbroadcastsd	%xmm1, %ymm14		/* ymm14 = beta  */

	movq	%r8, %rbx			/* rbx = tmp */
	movq	%r9, %r8			/* r8  = A   */

/* =====================================================================
   Stage 1 :  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
   innermost work is over j (4 and 8 columns at a time), k is summed
   into ymm accumulators, scaled by alpha at the end.
   ===================================================================== */
	movq	56(%rsp), %r9			/* B */

	xorq	%rax, %rax			/* i = 0 */
.Li1:
	cmpq	%r12, %rax
	jge	.Lst1_done

	movq	%rax, %rcx
	imulq	%r14, %rcx
	leaq	(%r8,%rcx,8), %rdi		/* rdi = &A[i][0] */

	movq	%rax, %rcx
	imulq	%r13, %rcx
	leaq	(%rbx,%rcx,8), %rsi		/* rsi = &tmp[i][0] */

	xorq	%rcx, %rcx			/* j = 0 */

	.p2align 4
.Lj1_8:
	movq	%r13, %r10			/* r10 = nj - j */
	subq	%rcx, %r10
	cmpq	$8, %r10
	jl	.Lj1_4

	leaq	(%r9,%rcx,8), %rdx		/* &B[0][j] */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm2, %ymm2, %ymm2
	xorq	%rbp, %rbp			/* k = 0 */
	.p2align 4
.Lk1_8:
	cmpq	%r14, %rbp
	jge	.Lk1_8e
	vbroadcastsd	(%rdi,%rbp,8), %ymm1	/* A[i][k] */
	vmulpd	(%rdx), %ymm1, %ymm3		/* B[k][j..j+3]   */
	vaddpd	%ymm3, %ymm0, %ymm0
	vmulpd	32(%rdx), %ymm1, %ymm3		/* B[k][j+4..j+7] */
	vaddpd	%ymm3, %ymm2, %ymm2
	leaq	(%rdx,%r13,8), %rdx		/* next row of B  */
	incq	%rbp
	jmp	.Lk1_8
.Lk1_8e:
	vmulpd	%ymm15, %ymm0, %ymm0		/* * alpha */
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm0,  (%rsi,%rcx,8)
	vmovupd	%ymm2, 32(%rsi,%rcx,8)
	addq	$8, %rcx
	jmp	.Lj1_8

.Lj1_4:
	movq	%r13, %r10
	subq	%rcx, %r10
	cmpq	$4, %r10
	jl	.Lj1_1

	leaq	(%r9,%rcx,8), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rbp, %rbp
	.p2align 4
.Lk1_4:
	cmpq	%r14, %rbp
	jge	.Lk1_4e
	vbroadcastsd	(%rdi,%rbp,8), %ymm1
	vmulpd	(%rdx), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	leaq	(%rdx,%r13,8), %rdx
	incq	%rbp
	jmp	.Lk1_4
.Lk1_4e:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lj1_8

/* remaining 1..3 columns, one at a time */
.Lj1_1:
	cmpq	%r13, %rcx
	jge	.Li1_next

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r9,%rcx,8), %rdx
	xorq	%rbp, %rbp
.Lk1_1:
	cmpq	%r14, %rbp
	jge	.Lk1_1e
	vmovsd	(%rdi,%rbp,8), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	(%rdx,%r13,8), %rdx
	incq	%rbp
	jmp	.Lk1_1
.Lk1_1e:
	vmulsd	%xmm15, %xmm0, %xmm0		/* * alpha */
	vmovsd	%xmm0, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Lj1_1

.Li1_next:
	incq	%rax
	jmp	.Li1
.Lst1_done:

/* =====================================================================
   Stage 2 :  D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
   ===================================================================== */
	movq	64(%rsp), %r10			/* C */
	movq	72(%rsp), %r11			/* D */

	xorq	%rax, %rax			/* i = 0 */
.Li2:
	cmpq	%r12, %rax
	jge	.Lst2_done

	movq	%rax, %rcx
	imulq	%r13, %rcx
	leaq	(%rbx,%rcx,8), %rsi		/* rsi = &tmp[i][0] */

	movq	%rax, %rcx
	imulq	%r15, %rcx
	leaq	(%r11,%rcx,8), %rdi		/* rdi = &D[i][0] */

	xorq	%rcx, %rcx			/* j = 0 */

	.p2align 4
.Lj2_8:
	movq	%r15, %r8			/* r8 = nl - j  (scratch) */
	subq	%rcx, %r8
	cmpq	$8, %r8
	jl	.Lj2_4

	leaq	(%r10,%rcx,8), %rdx		/* &C[0][j] */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm2, %ymm2, %ymm2
	xorq	%rbp, %rbp			/* k = 0 */
	.p2align 4
.Lk2_8:
	cmpq	%r13, %rbp			/* k < nj */
	jge	.Lk2_8e
	vbroadcastsd	(%rsi,%rbp,8), %ymm1	/* tmp[i][k] */
	vmulpd	(%rdx), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmulpd	32(%rdx), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	leaq	(%rdx,%r15,8), %rdx		/* next row of C */
	incq	%rbp
	jmp	.Lk2_8
.Lk2_8e:
	vmovupd	(%rdi,%rcx,8), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4		/* beta * D[i][j..] */
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdi,%rcx,8)
	vmovupd	32(%rdi,%rcx,8), %ymm5
	vmulpd	%ymm14, %ymm5, %ymm5
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	%ymm5, 32(%rdi,%rcx,8)
	addq	$8, %rcx
	jmp	.Lj2_8

.Lj2_4:
	movq	%r15, %r8
	subq	%rcx, %r8
	cmpq	$4, %r8
	jl	.Lj2_1

	leaq	(%r10,%rcx,8), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rbp, %rbp
	.p2align 4
.Lk2_4:
	cmpq	%r13, %rbp
	jge	.Lk2_4e
	vbroadcastsd	(%rsi,%rbp,8), %ymm1
	vmulpd	(%rdx), %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	leaq	(%rdx,%r15,8), %rdx
	incq	%rbp
	jmp	.Lk2_4
.Lk2_4e:
	vmovupd	(%rdi,%rcx,8), %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lj2_8

/* remaining 1..3 columns, one at a time */
.Lj2_1:
	cmpq	%r15, %rcx
	jge	.Li2_next

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r10,%rcx,8), %rdx
	xorq	%rbp, %rbp
.Lk2_1:
	cmpq	%r13, %rbp
	jge	.Lk2_1e
	vmovsd	(%rsi,%rbp,8), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	leaq	(%rdx,%r15,8), %rdx
	incq	%rbp
	jmp	.Lk2_1
.Lk2_1e:
	vmovsd	(%rdi,%rcx,8), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2		/* beta * D[i][j] */
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rcx,8)
	incq	%rcx
	jmp	.Lj2_1

.Li2_next:
	incq	%rax
	jmp	.Li2
.Lst2_done:

	vzeroupper

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
