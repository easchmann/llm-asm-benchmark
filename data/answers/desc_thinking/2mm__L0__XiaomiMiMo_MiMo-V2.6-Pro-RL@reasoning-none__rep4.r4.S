	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	vmovsd	%xmm0, -8(%rbp)		// alpha
	vmovsd	%xmm1, -16(%rbp)	// beta

	movq	%rdi, %rbx		// ni (64-bit, use signed)
	movq	%rsi, %r12		// nj
	movq	%rdx, %r13		// nk
	movq	%rcx, %r14		// nl

	movq	%r8, %r15		// tmp
	movq	%r9, %rax		// A
	movq	%rax, -24(%rbp)		// save A

	vbroadcastsd	-8(%rbp), %ymm15
	movq	%r12, %rcx
	shlq	$3, %rcx
	movq	%rcx, -32(%rbp)		// strideB = nj*8

	// ---------- PHASE 1 ----------
	xorq	%r8, %r8		// i = 0
.Lp1_i:
	cmpq	%rbx, %r8
	jge	.Lp1_done

	movq	-24(%rbp), %rax		// A
	movq	%r8, %rdi
	imulq	%r13, %rdi
	leaq	(%rax, %rdi, 8), %rax	// rax = &A[i][0]
	movq	%rax, -40(%rbp)

	movq	%r8, %rsi
	imulq	%r12, %rsi
	leaq	(%r15, %rsi, 8), %rsi	// rsi = &tmp[i][0]
	movq	%rsi, -48(%rbp)

	movq	16(%rbp), %r9		// B

	xorq	%rdx, %rdx		// j = 0
.Lp1_jv:
	leaq	4(%rdx), %rax
	cmpq	%r12, %rax
	jg	.Lp1_jv_done

	movq	%rdx, -64(%rbp)		// save j
	leaq	(%r9, %rdx, 8), %rcx	// rcx = &B[0][j]
	vpxor	%xmm0, %xmm0, %ymm0	// acc = 0

	xorq	%rdi, %rdi		// k = 0
.Lp1_kv:
	cmpq	%r13, %rdi
	jge	.Lp1_kv_done

	movq	-40(%rbp), %rax
	vbroadcastsd	(%rax, %rdi, 8), %ymm1	// A[i][k] replicated
	vmulpd	%ymm1, %ymm15, %ymm2		// alpha * A[i][k]
	vmulpd	(%rcx), %ymm2, %ymm3		// alpha*A*B
	vaddpd	%ymm3, %ymm0, %ymm0

	movq	-32(%rbp), %rax
	addq	%rax, %rcx
	incq	%rdi
	jmp	.Lp1_kv
.Lp1_kv_done:
	movq	-48(%rbp), %rsi
	movq	-64(%rbp), %rdx
	vmovupd	%ymm0, (%rsi, %rdx, 8)
	addq	$4, %rdx
	jmp	.Lp1_jv
.Lp1_jv_done:

	// scalar tail
.Lp1_js:
	cmpq	%r12, %rdx
	jge	.Lp1_i_next

	vpxor	%xmm0, %xmm0, %xmm0
	movq	%rdx, -64(%rbp)
	leaq	(%r9, %rdx, 8), %rcx	// &B[0][j]
	xorq	%rdi, %rdi
.Lp1_ks:
	cmpq	%r13, %rdi
	jge	.Lp1_ks_done

	movq	-40(%rbp), %rax
	vbroadcastsd	(%rax, %rdi, 8), %xmm1
	vmulpd	%xmm1, %xmm15, %xmm2
	vmulsd	(%rcx), %xmm2, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0

	movq	-32(%rbp), %rax
	addq	%rax, %rcx
	incq	%rdi
	jmp	.Lp1_ks
.Lp1_ks_done:
	movq	-48(%rbp), %rsi
	movq	-64(%rbp), %rdx
	vmovsd	%xmm0, (%rsi, %rdx, 8)
	incq	%rdx
	jmp	.Lp1_js

.Lp1_i_next:
	incq	%r8
	jmp	.Lp1_i

.Lp1_done:
	vzeroupper

	// ---------- PHASE 2 ----------
	movq	24(%rbp), %r9		// C
	movq	32(%rbp), %r10		// D

	xorq	%r8, %r8		// i = 0
.Lp2_i:
	cmpq	%rbx, %r8
	jge	.Lp2_done

	movq	%r8, %rax
	imulq	%r12, %rax
	leaq	(%r15, %rax, 8), %r11	// &tmp[i][0]

	movq	%r8, %rax
	imulq	%r14, %rax
	leaq	(%r10, %rax, 8), %r13	// &D[i][0]  (r13 freed: nk whole done)

	xorq	%rdx, %rdx		// j = 0
.Lp2_j:
	cmpq	%r14, %rdx
	jge	.Lp2_i_next

	vmovsd	-16(%rbp), %xmm3
	vmulsd	(%r13, %rdx, 8), %xmm3, %xmm0	// acc = beta * D[i][j]

	movq	%rdx, -64(%rbp)
	leaq	(%r9, %rdx, 8), %rcx	// &C[0][j]
	xorq	%rdi, %rdi		// k = 0
	movq	%r14, %rax
	shlq	$3, %rax		// stride C = nl*8
.Lp2_k:
	cmpq	%r12, %rdi
	jge	.Lp2_k_done

	vmovsd	(%r11, %rdi, 8), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	%rax, %rcx
	incq	%rdi
	jmp	.Lp2_k
.Lp2_k_done:
	movq	-64(%rbp), %rdx
	vmovsd	%xmm0, (%r13, %rdx, 8)
	incq	%rdx
	jmp	.Lp2_j
.Lp2_i_next:
	incq	%r8
	jmp	.Lp2_i

.Lp2_done:
	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.note.GNU-stack,"",@progbits
