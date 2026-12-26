/*  mm3 :  G = (A*B)(C*D)     scratch: E = A*B, F = C*D
 *
 *      A : ni x nk        B : nk x nj        C : nj x nm        D : nm x nl
 *      E : ni x nj        F : nj x nl        G : ni x nl        (row major)
 *
 *  All three products are evaluated in "axpy" order so that the inner
 *  loop streams contiguous rows:
 *
 *      E = A*B :  for i      for k      E[i,*] += A[i,k] * B[k,*]
 *      F = C*D :  for j      for m      F[j,*] += C[j,m] * D[m,*]
 *      G = E*F :  for i      for j      G[i,*] += E[i,j] * F[j,*]
 *
 *  The inner kernels use AVX (4 doubles) unrolled twice (8 doubles),
 *  a single 4-wide step and an SSE/AVX scalar remainder, so any row
 *  length is handled correctly.  B, D and F rows are walked with a
 *  running pointer that ends up at the next row, hence no inner-loop
 *  address arithmetic is needed.
 */

	.section	.note.GNU-stack,"",@progbits

	.text
	.globl	mm3
	.type	mm3, @function
	.p2align	4
mm3:
	/* ---- prologue: 6 callee-saved registers (48 bytes) ---- */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* sizes + E live in callee-saved registers for the whole routine */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8,  %rbx		/* nm */
	movq	%r9,  %rbp		/* E  */

	/* stack arguments after the six pushes:
	     56(%rsp)=A   64(%rsp)=B   72(%rsp)=F
	     80(%rsp)=C   88(%rsp)=D   96(%rsp)=G                */

	/* =======================  E = A * B  ======================= */
	movq	56(%rsp), %r8		/* walking pointer into A */
	movq	64(%rsp), %r9		/* base of B              */
	movq	%r12, %rsi		/* rows left = ni         */
	movq	%rbp, %rdx		/* current row of E       */

.L1row:
	/* ---- zero one row of E (r13 = nj elements) ---- */
	movq	%rdx, %rdi
	movq	%r13, %rax
	vpxor	%ymm0, %ymm0, %ymm0
	cmpq	$8, %rax
	jb	.L1z4
.L1z8:
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm0, 32(%rdi)
	addq	$64, %rdi
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.L1z8
.L1z4:
	cmpq	$4, %rax
	jb	.L1z1
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rax
.L1z1:
	testq	%rax, %rax
	jz	.L1zdone
.L1z1l:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jnz	.L1z1l
.L1zdone:

	/* ---- E[i,*] += A[i,k] * B[k,*],  k = 0 .. nk-1 ---- */
	movq	%r9, %r10		/* walking pointer into B */
	movq	%r14, %rcx		/* nk iterations          */
	testq	%rcx, %rcx
	jz	.L1kdone
.L1k:
	vbroadcastsd	(%r8), %ymm3		/* scalar A[i,k] */
	movq	%rdx, %rdi			/* E row      */
	movq	%r13, %rax			/* nj elements */
	cmpq	$8, %rax
	jb	.L1ax4
.L1ax8:
	vmulpd	%ymm3, (%r10), %ymm0
	vmulpd	%ymm3, 32(%r10), %ymm1
	vaddpd	%ymm0, (%rdi), %ymm0
	vaddpd	%ymm1, 32(%rdi), %ymm1
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %r10
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.L1ax8
.L1ax4:
	cmpq	$4, %rax
	jb	.L1ax1
	vmulpd	%ymm3, (%r10), %ymm0
	vaddpd	%ymm0, (%rdi), %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %r10
	subq	$4, %rax
.L1ax1:
	testq	%rax, %rax
	jz	.L1knext
.L1ax1l:
	vmulsd	%xmm3, (%r10), %xmm0
	vaddsd	%xmm0, (%rdi), %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %r10
	decq	%rax
	jnz	.L1ax1l
.L1knext:
	addq	$8, %r8			/* next element of A[i,*] */
	decq	%rcx
	jnz	.L1k
.L1kdone:
	leaq	(%rdx, %r13, 8), %rdx	/* next row of E */
	decq	%rsi
	jnz	.L1row

	/* =======================  F = C * D  ======================= */
	movq	72(%rsp), %r9		/* current row of F       */
	movq	80(%rsp), %r8		/* walking pointer into C */
	movq	88(%rsp), %r14		/* base of D              */
	movq	%r13, %rsi		/* rows left = nj         */

.L2row:
	/* ---- zero one row of F (r15 = nl elements) ---- */
	movq	%r9, %rdi
	movq	%r15, %rax
	vpxor	%ymm0, %ymm0, %ymm0
	cmpq	$8, %rax
	jb	.L2z4
.L2z8:
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm0, 32(%rdi)
	addq	$64, %rdi
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.L2z8
.L2z4:
	cmpq	$4, %rax
	jb	.L2z1
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rax
.L2z1:
	testq	%rax, %rax
	jz	.L2zdone
.L2z1l:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jnz	.L2z1l
.L2zdone:

	/* ---- F[j,*] += C[j,m] * D[m,*],  m = 0 .. nm-1 ---- */
	movq	%r14, %r10		/* walking pointer into D */
	movq	%rbx, %rcx		/* nm iterations          */
	testq	%rcx, %rcx
	jz	.L2kdone
.L2k:
	vbroadcastsd	(%r8), %ymm3		/* scalar C[j,m] */
	movq	%r9, %rdi			/* F row        */
	movq	%r15, %rax			/* nl elements  */
	cmpq	$8, %rax
	jb	.L2ax4
.L2ax8:
	vmulpd	%ymm3, (%r10), %ymm0
	vmulpd	%ymm3, 32(%r10), %ymm1
	vaddpd	%ymm0, (%rdi), %ymm0
	vaddpd	%ymm1, 32(%rdi), %ymm1
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %r10
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.L2ax8
.L2ax4:
	cmpq	$4, %rax
	jb	.L2ax1
	vmulpd	%ymm3, (%r10), %ymm0
	vaddpd	%ymm0, (%rdi), %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %r10
	subq	$4, %rax
.L2ax1:
	testq	%rax, %rax
	jz	.L2knext
.L2ax1l:
	vmulsd	%xmm3, (%r10), %xmm0
	vaddsd	%xmm0, (%rdi), %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %r10
	decq	%rax
	jnz	.L2ax1l
.L2knext:
	addq	$8, %r8			/* next element of C[j,*] */
	decq	%rcx
	jnz	.L2k
.L2kdone:
	leaq	(%r9, %r15, 8), %r9	/* next row of F */
	decq	%rsi
	jnz	.L2row

	/* =======================  G = E * F  ======================= */
	movq	96(%rsp), %r9		/* current row of G       */
	movq	72(%rsp), %r14		/* base of F              */
	movq	%r12, %rsi		/* rows left = ni         */
					/* rbp walks over E       */

.L3row:
	/* ---- zero one row of G (r15 = nl elements) ---- */
	movq	%r9, %rdi
	movq	%r15, %rax
	vpxor	%ymm0, %ymm0, %ymm0
	cmpq	$8, %rax
	jb	.L3z4
.L3z8:
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm0, 32(%rdi)
	addq	$64, %rdi
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.L3z8
.L3z4:
	cmpq	$4, %rax
	jb	.L3z1
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rax
.L3z1:
	testq	%rax, %rax
	jz	.L3zdone
.L3z1l:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rax
	jnz	.L3z1l
.L3zdone:

	/* ---- G[i,*] += E[i,j] * F[j,*],  j = 0 .. nj-1 ---- */
	movq	%r14, %r10		/* walking pointer into F */
	movq	%r13, %rcx		/* nj iterations          */
	testq	%rcx, %rcx
	jz	.L3kdone
.L3k:
	vbroadcastsd	(%rbp), %ymm3		/* scalar E[i,j] */
	movq	%r9, %rdi			/* G row        */
	movq	%r15, %rax			/* nl elements  */
	cmpq	$8, %rax
	jb	.L3ax4
.L3ax8:
	vmulpd	%ymm3, (%r10), %ymm0
	vmulpd	%ymm3, 32(%r10), %ymm1
	vaddpd	%ymm0, (%rdi), %ymm0
	vaddpd	%ymm1, 32(%rdi), %ymm1
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	addq	$64, %rdi
	addq	$64, %r10
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.L3ax8
.L3ax4:
	cmpq	$4, %rax
	jb	.L3ax1
	vmulpd	%ymm3, (%r10), %ymm0
	vaddpd	%ymm0, (%rdi), %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %r10
	subq	$4, %rax
.L3ax1:
	testq	%rax, %rax
	jz	.L3knext
.L3ax1l:
	vmulsd	%xmm3, (%r10), %xmm0
	vaddsd	%xmm0, (%rdi), %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %r10
	decq	%rax
	jnz	.L3ax1l
.L3knext:
	addq	$8, %rbp		/* next element of E[i,*] */
	decq	%rcx
	jnz	.L3k
.L3kdone:
	leaq	(%r9, %r15, 8), %r9	/* next row of G */
	decq	%rsi
	jnz	.L3row

	/* ---- epilogue ---- */
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
