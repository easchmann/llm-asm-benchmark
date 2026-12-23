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

	movq	%rdi, %rbx		// rbx = ni
	movq	%rsi, %r13		// r13 = nj
	movq	%rdx, %r14		// r14 = nk
	movq	%rcx, %r15		// r15 = nl

	movq	%r8, %rdi		// rdi = tmp
	movq	%r9, %rcx		// rcx = A

	movq	16(%rbp), %r10		// r10 = B

	vbroadcastsd	%xmm0, %ymm15	// alpha broadcast
	vbroadcastsd	%xmm1, %ymm14	// beta broadcast
	vmovsd	%xmm1, -8(%rsp)		// store beta for scalar phase 2

	// ================= PHASE 1 =================
	// tmp[i,j] = sum_k alpha*A[i,k]*B[k,j]
	xorq	%r12, %r12		// i = 0
.Lp1_i:
	cmpq	%rbx, %r12
	jge	.Lp1_done

	movq	%r12, %rax
	imulq	%r14, %rax
	leaq	(%rcx, %rax, 8), %r8	// r8 = &A[i][0]

	movq	%r12, %rax
	imulq	%r13, %rax
	leaq	(%rdi, %rax, 8), %r11	// r11 = &tmp[i][0]

	movq	%r13, %rax
	shlq	$3, %rax
	movq	%rax, -16(%rsp)		// rowBstride = nj*8 (for pass1 & pass2)

	// ---- vectorized j: 4 at a time
	xorq	%r9, %r9		// j = 0
.Lp1_jv:
	leaq	4(%r9), %rax
	cmpq	%r13, %rax
	jg	.Lp1_jv_done

	vpxor	%ymm0, %ymm0, %ymm0	// acc = 0
	leaq	(%r10, %r9, 8), %rsi	// &B[0][j]
	movq	-16(%rsp), %rdx		// stride

	xorq	%rax, %rax		// k = 0
.Lp1_kv:
	cmpq	%r14, %rax
	jge	.Lp1_kv_done

	vmovddup	(%r8, %rax, 8), %ymm1	// A[i][k] replicated
	vmulpd	%ymm15, %ymm1, %ymm1	// alpha * A[i][k]
	vmulpd	(%rsi), %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	%rdx, %rsi		// advance B pointer by nj*8
	incq	%rax
	jmp	.Lp1_kv
.Lp1_kv_done:

	vmovupd	%ymm0, (%r11, %r9, 8)
	addq	$4, %r9
	jmp	.Lp1_jv
.Lp1_jv_done:

	// ---- scalar tail j
.Lp1_js:
	cmpq	%r13, %r9
	jge	.Lp1_i_next

	vpxor	%xmm0, %xmm0, %xmm0	// acc = 0
	movq	%r9, %rax
	shlq	$3, %rax
	addq	%r10, %rax		// rax = &B[0][j]
	movq	-16(%rsp), %rdx		// stride

	xorq	%rsi, %rsi		// k = 0
.Lp1_ks:
	cmpq	%r14, %rsi
	jge	.Lp1_ks_done

	vmovddup	(%r8, %rsi, 8), %xmm1	// A[i][k] replicated
	vmulpd	%xmm15, %xmm1, %xmm1	// alpha * A[i][k]
	vmulsd	(%rax), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	%rdx, %rax		// advance B pointer
	incq	%rsi
	jmp	.Lp1_ks
.Lp1_ks_done:

	vmovsd	%xmm0, (%r11, %r9, 8)
	incq	%r9
	jmp	.Lp1_js

.Lp1_i_next:
	incq	%r12
	jmp	.Lp1_i
.Lp1_done:

	// ================= PHASE 2 =================
	movq	24(%rbp), %r10		// r10 = C
	movq	32(%rbp), %r11		// r11 = D

	xorq	%r12, %r12		// i = 0
.Lp2_i:
	cmpq	%rbx, %r12
	jge	.Lp2_done

	movq	%r12, %rax
	imulq	%r13, %rax
	leaq	(%rdi, %rax, 8), %r8	// r8 = &tmp[i][0]

	movq	%r12, %rax
	imulq	%r15, %rax
	leaq	(%r11, %rax, 8), %r9	// r9 = &D[i][0]

	xorq	%rcx, %rcx		// j = 0
.Lp2_j:
	cmpq	%r15, %rcx
	jge	.Lp2_i_next

	// acc = beta * D[i][j]
	vmulsd	-8(%rsp), (%r9, %rcx, 8), %xmm0

	// sum_k tmp[i][k] * C[k][j]
	movq	%rcx, %rax
	shlq	$3, %rax
	addq	%r10, %rax		// rax = &C[0][j]
	xorq	%rsi, %rsi
	movq	%r15, %rdx
	shlq	$3, %rdx		// rdx = nl*8
.Lp2_k:
	cmpq	%r13, %rsi
	jge	.Lp2_k_done

	vmovsd	(%r8, %rsi, 8), %xmm1
	vmulsd	(%rax), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	%rdx, %rax		// advance C pointer by nl*8

	incq	%rsi
	jmp	.Lp2_k
.Lp2_k_done:

	vmovsd	%xmm0, (%r9, %rcx, 8)
	incq	%rcx
	jmp	.Lp2_j
.Lp2_i_next:
	incq	%r12
	jmp	.Lp2_i
.Lp2_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	movq	%rbp, %rsp
	popq	%rbp
	ret
