/* mm3: compute E = A*B, F = C*D, G = E*F */
	.text
	.globl mm3
	.type mm3, @function
mm3:
	/* Prologue */
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	/* Save dimensions in callee-saved registers */
	movq	%rdi, %r12		/* r12 = ni */
	movq	%rsi, %r13		/* r13 = nj */
	movq	%rdx, %r14		/* r14 = nk */
	movq	%rcx, %r15		/* r15 = nl */
	movq	%r8,  %rbx		/* rbx = nm */

	/* Save pointer arguments in local stack slots */
	movq	%r9, -48(%rbp)		/* E */
	movq	16(%rbp), %rax
	movq	%rax, -56(%rbp)		/* A */
	movq	24(%rbp), %rax
	movq	%rax, -64(%rbp)		/* B */
	movq	32(%rbp), %rax
	movq	%rax, -72(%rbp)		/* F */
	movq	40(%rbp), %rax
	movq	%rax, -80(%rbp)		/* C */
	movq	48(%rbp), %rax
	movq	%rax, -88(%rbp)		/* D */
	movq	56(%rbp), %rax
	movq	%rax, -96(%rbp)		/* G */

	/* ---------- E = A * B ---------- */
	/* Zero E (ni * nj doubles) */
	movq	%r12, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx
	movq	-48(%rbp), %rdi
	xorl	%eax, %eax
	rep stosq

	movq	-56(%rbp), %r8		/* r8 = A */
	movq	-64(%rbp), %r9		/* r9 = B */

	xorq	%r10, %r10		/* i = 0 */
.L_E_i:
	/* rax = A + i*nk */
	movq	%r8, %rax
	movq	%r10, %rcx
	imulq	%r14, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax

	/* rdx = E + i*nj */
	movq	-48(%rbp), %rdx
	movq	%r10, %rcx
	imulq	%r13, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rdx

	xorq	%r11, %r11		/* k = 0 */
.L_E_k:
	movsd	(%rax,%r11,8), %xmm1	/* a = A[i][k] */

	/* rcx = B + k*nj */
	movq	%r9, %rcx
	movq	%r11, %rsi
	imulq	%r13, %rsi
	shlq	$3, %rsi
	addq	%rsi, %rcx

	xorq	%rsi, %rsi		/* j = 0 */
.L_E_j:
	movsd	(%rcx,%rsi,8), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	(%rdx,%rsi,8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx,%rsi,8)
	incq	%rsi
	cmpq	%r13, %rsi
	jl	.L_E_j

	incq	%r11
	cmpq	%r14, %r11
	jl	.L_E_k

	incq	%r10
	cmpq	%r12, %r10
	jl	.L_E_i

	/* ---------- F = C * D ---------- */
	/* Zero F (nj * nl doubles) */
	movq	%r13, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	movq	-72(%rbp), %rdi
	xorl	%eax, %eax
	rep stosq

	movq	-80(%rbp), %r8		/* r8 = C */
	movq	-88(%rbp), %r9		/* r9 = D */

	xorq	%r10, %r10		/* i = 0 (over nj) */
.L_F_i:
	/* rax = C + i*nm */
	movq	%r8, %rax
	movq	%r10, %rcx
	imulq	%rbx, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax

	/* rdx = F + i*nl */
	movq	-72(%rbp), %rdx
	movq	%r10, %rcx
	imulq	%r15, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rdx

	xorq	%r11, %r11		/* k = 0 (over nm) */
.L_F_k:
	movsd	(%rax,%r11,8), %xmm1	/* c = C[i][k] */

	/* rcx = D + k*nl */
	movq	%r9, %rcx
	movq	%r11, %rsi
	imulq	%r15, %rsi
	shlq	$3, %rsi
	addq	%rsi, %rcx

	xorq	%rsi, %rsi		/* j = 0 (over nl) */
.L_F_j:
	movsd	(%rcx,%rsi,8), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	(%rdx,%rsi,8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx,%rsi,8)
	incq	%rsi
	cmpq	%r15, %rsi
	jl	.L_F_j

	incq	%r11
	cmpq	%rbx, %r11
	jl	.L_F_k

	incq	%r10
	cmpq	%r13, %r10
	jl	.L_F_i

	/* ---------- G = E * F ---------- */
	/* Zero G (ni * nl doubles) */
	movq	%r12, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	movq	-96(%rbp), %rdi
	xorl	%eax, %eax
	rep stosq

	movq	-48(%rbp), %r8		/* r8 = E */
	movq	-72(%rbp), %r9		/* r9 = F */

	xorq	%r10, %r10		/* i = 0 (over ni) */
.L_G_i:
	/* rax = E + i*nj */
	movq	%r8, %rax
	movq	%r10, %rcx
	imulq	%r13, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rax

	/* rdx = G + i*nl */
	movq	-96(%rbp), %rdx
	movq	%r10, %rcx
	imulq	%r15, %rcx
	shlq	$3, %rcx
	addq	%rcx, %rdx

	xorq	%r11, %r11		/* k = 0 (over nj) */
.L_G_k:
	movsd	(%rax,%r11,8), %xmm1	/* e = E[i][k] */

	/* rcx = F + k*nl */
	movq	%r9, %rcx
	movq	%r11, %rsi
	imulq	%r15, %rsi
	shlq	$3, %rsi
	addq	%rsi, %rcx

	xorq	%rsi, %rsi		/* j = 0 (over nl) */
.L_G_j:
	movsd	(%rcx,%rsi,8), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	(%rdx,%rsi,8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx,%rsi,8)
	incq	%rsi
	cmpq	%r15, %rsi
	jl	.L_G_j

	incq	%r11
	cmpq	%r13, %r11
	jl	.L_G_k

	incq	%r10
	cmpq	%r12, %r10
	jl	.L_G_i

	/* Epilogue */
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3
