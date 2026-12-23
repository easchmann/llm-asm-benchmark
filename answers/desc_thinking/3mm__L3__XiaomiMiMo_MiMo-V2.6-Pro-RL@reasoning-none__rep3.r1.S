	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	/* ---------- prologue ---------- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* register args */
	movq	%rdi, %r15		/* r15 = ni */
	movq	%rsi, %r14		/* r14 = nj */
	movq	%rdx, %r13		/* r13 = nk */
	movq	%rcx, %r12		/* r12 = nl */
	movq	%r8,  %rbp		/* rbp = nm */
	movq	%r9,  %r11		/* r11 = E */

	/* stack args:
	   after 6 pushes (each 8 bytes) rsp is 48 below its entry value,
	   so the 7th..12th args (which were at old_rsp+8 .. old_rsp+48)
	   sit at rsp+56 .. rsp+96.  We stash A,B,C,D,G into the red zone
	   (leaf function, no calls) so that all are available later. */
	movq	56(%rsp), %rax		/* A */
	movq	%rax, -8(%rsp)		/* red-zone slot 1: A */
	movq	64(%rsp), %rax		/* B */
	movq	%rax, -16(%rsp)		/* red-zone slot 2: B */
	movq	72(%rsp), %r10		/* r10 = F (kept in register) */
	movq	80(%rsp), %rax		/* C */
	movq	%rax, -24(%rsp)		/* red-zone slot 3: C */
	movq	88(%rsp), %rax		/* D */
	movq	%rax, -32(%rsp)		/* red-zone slot 4: D */
	movq	96(%rsp), %rax		/* G */
	movq	%rax, -40(%rsp)		/* red-zone slot 5: G */

	/* ============================================================
	   Part 1:  E = A * B
	     A: nk cols  (A[i][k] = A[i*nk + k])
	     B: nj cols  (B[k][j] = B[k*nj + j])
	     E: nj cols  (E[i][j] = E[i*nj + j])
	   ============================================================ */
	xorq	%rdi, %rdi		/* i = 0 */
.LiA:
	movq	%rdi, %rcx
	imulq	%r13, %rcx		/* rcx = i*nk  (row offset in A) */
	movq	%rdi, %r8
	imulq	%r14, %r8		/* r8  = i*nj  (row offset in E) */
	xorq	%rsi, %rsi		/* j = 0 */
.LjA:
	xorpd	%xmm2, %xmm2		/* acc = 0 */
	xorq	%rdx, %rdx		/* k = 0 */
.LkA:
	/* xmm0 = A[i][k] */
	leaq	(%rcx,%rdx), %rbx
	movq	-8(%rsp), %rax
	movsd	(%rax,%rbx,8), %xmm0
	/* xmm1 = B[k][j] */
	movq	%rdx, %r9
	imulq	%r14, %r9		/* r9 = k*nj */
	leaq	(%r9,%rsi), %rbx
	movq	-16(%rsp), %rax
	movsd	(%rax,%rbx,8), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2
	incq	%rdx
	cmpq	%r13, %rdx
	jl	.LkA
	/* E[i][j] = acc */
	leaq	(%r8,%rsi), %rbx
	movsd	%xmm2, (%r11,%rbx,8)
	incq	%rsi
	cmpq	%r14, %rsi
	jl	.LjA
	incq	%rdi
	cmpq	%r15, %rdi
	jl	.LiA

	/* ============================================================
	   Part 2:  F = C * D
	     C: nm cols  (C[i][k] = C[i*nm + k])
	     D: nl cols  (D[k][j] = D[k*nl + j])
	     F: nl cols  (F[i][j] = F[i*nl + j])
	   ============================================================ */
	xorq	%rdi, %rdi		/* i in [0, nj) */
.LiB:
	movq	%rdi, %rcx
	imulq	%rbp, %rcx		/* rcx = i*nm (row off in C) */
	movq	%rdi, %r8
	imulq	%r12, %r8		/* r8  = i*nl (row off in F) */
	xorq	%rsi, %rsi		/* j in [0, nl) */
.LjB:
	xorpd	%xmm2, %xmm2
	xorq	%rdx, %rdx		/* k in [0, nm) */
.LkB:
	/* xmm0 = C[i][k] */
	leaq	(%rcx,%rdx), %rbx
	movq	-24(%rsp), %rax
	movsd	(%rax,%rbx,8), %xmm0
	/* xmm1 = D[k][j] */
	movq	%rdx, %r9
	imulq	%r12, %r9		/* r9 = k*nl */
	leaq	(%r9,%rsi), %rbx
	movq	-32(%rsp), %rax
	movsd	(%rax,%rbx,8), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2
	incq	%rdx
	cmpq	%rbp, %rdx
	jl	.LkB
	/* F[i][j] = acc */
	leaq	(%r8,%rsi), %rbx
	movsd	%xmm2, (%r10,%rbx,8)
	incq	%rsi
	cmpq	%r12, %rsi
	jl	.LjB
	incq	%rdi
	cmpq	%r14, %rdi
	jl	.LiB

	/* ============================================================
	   Part 3:  G = E * F
	     E: nj cols  (E[i][k] = E[i*nj + k])
	     F: nl cols  (F[k][j] = F[k*nl + j])
	     G: nl cols  (G[i][j] = G[i*nl + j])
	   ============================================================ */
	movq	-40(%rsp), %rbp		/* rbp = G base (nm no longer needed) */

	xorq	%rdi, %rdi		/* i in [0, ni) */
.LiC:
	movq	%rdi, %rcx
	imulq	%r14, %rcx		/* rcx = i*nj (row off in E) */
	movq	%rdi, %r8
	imulq	%r12, %r8		/* r8  = i*nl (row off in G) */
	xorq	%rsi, %rsi		/* j in [0, nl) */
.LjC:
	xorpd	%xmm2, %xmm2
	xorq	%rdx, %rdx		/* k in [0, nj) */
.LkC:
	/* xmm0 = E[i][k] */
	leaq	(%rcx,%rdx), %rbx
	movsd	(%r11,%rbx,8), %xmm0
	/* xmm1 = F[k][j] */
	movq	%rdx, %r9
	imulq	%r12, %r9		/* r9 = k*nl */
	leaq	(%r9,%rsi), %rbx
	movsd	(%r10,%rbx,8), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	%xmm0, %xmm2
	incq	%rdx
	cmpq	%r14, %rdx
	jl	.LkC
	/* G[i][j] = acc */
	leaq	(%r8,%rsi), %rbx
	movsd	%xmm2, (%rbp,%rbx,8)
	incq	%rsi
	cmpq	%r12, %rsi
	jl	.LjC
	incq	%rdi
	cmpq	%r15, %rdi
	jl	.LiC

	/* ---------- epilogue ---------- */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3
