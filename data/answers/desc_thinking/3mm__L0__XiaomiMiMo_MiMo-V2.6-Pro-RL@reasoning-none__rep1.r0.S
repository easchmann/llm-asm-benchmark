	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	# rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	# Stack args (at entry rsp+8..): A, B, F, C, D, G
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$48, %rsp

	# After 6 pushes + 48-byte frame, entry rsp == current rsp + 96,
	# so stack args are at rsp+104 ... rsp+144.
	# Our 48-byte frame: 0=A, 8=B, 16=nk, 24=nl, 32=nm, 40=E

	movq	%rdi, %r14                  # r14 = ni
	movq	%rsi, %r15                  # r15 = nj

	movq	104(%rsp), %rax
	movq	%rax, 0(%rsp)               # A
	movq	112(%rsp), %rax
	movq	%rax, 8(%rsp)               # B
	movq	%rdx, 16(%rsp)              # nk
	movq	%rcx, 24(%rsp)              # nl
	movq	%r8,  32(%rsp)              # nm
	movq	%r9,  40(%rsp)              # E

	movq	120(%rsp), %rbx             # rbx = F
	movq	128(%rsp), %r12             # r12 = C
	movq	136(%rsp), %rbp             # rbp = D
	movq	144(%rsp), %r13             # r13 = G

	# =============== Block 1: E = A * B ===============
	# E: ni x nj, A: ni x nk, B: nk x nj
	xorq	%r8, %r8                    # i = 0
.L1_i:
	cmpq	%r14, %r8
	jae	.L1_i_end

	movq	40(%rsp), %r9
	movq	%r8, %rax
	imulq	%r15, %rax                  # i * nj
	leaq	(%r9,%rax,8), %r9           # r9 = &E[i][0]

	# zero E[i][0..nj)
	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r9, %rdi
	movq	%r15, %rsi
.L1_zv:
	cmpq	$4, %rsi
	jb	.L1_zs
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	jmp	.L1_zv
.L1_zs:
	testq	%rsi, %rsi
	jz	.L1_zd
.L1_zsl:
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.L1_zsl
.L1_zd:

	# k loop
	movq	0(%rsp), %rax               # A
	movq	%r8, %rcx
	imulq	16(%rsp), %rcx              # i * nk
	leaq	(%rax,%rcx,8), %r10         # r10 = &A[i][0]

	xorq	%rdx, %rdx                  # k = 0
.L1_k:
	movq	16(%rsp), %rax
	cmpq	%rax, %rdx
	jae	.L1_k_end

	vbroadcastsd (%r10,%rdx,8), %ymm0  # {A[i][k]} x 4

	movq	8(%rsp), %rax                # B
	movq	%rdx, %rcx
	imulq	%r15, %rcx                  # k * nj
	leaq	(%rax,%rcx,8), %rsi         # rsi = &B[k][0]
	movq	%r9, %rdi                    # rdi = &E[i][0]
	movq	%r15, %rcx                  # j count
.L1_j:
	cmpq	$4, %rcx
	jb	.L1_js
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.L1_j
.L1_js:
	testq	%rcx, %rcx
	jz	.L1_j_end
.L1_jsl:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdi), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.L1_jsl
.L1_j_end:
	incq	%rdx
	jmp	.L1_k
.L1_k_end:
	incq	%r8
	jmp	.L1_i
.L1_i_end:

	# =============== Block 2: F = C * D ===============
	# C: nj x nm (r12), D: nm x nl (rbp), F: nj x nl (rbx)
	xorq	%r8, %r8                    # i = 0
.L2_i:
	cmpq	%r15, %r8
	jae	.L2_i_end

	movq	%r8, %rax
	imulq	24(%rsp), %rax              # i * nl
	leaq	(%rbx,%rax,8), %r9          # r9 = &F[i][0]

	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r9, %rdi
	movq	24(%rsp), %rsi
.L2_zv:
	cmpq	$4, %rsi
	jb	.L2_zs
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	jmp	.L2_zv
.L2_zs:
	testq	%rsi, %rsi
	jz	.L2_zd
.L2_zsl:
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.L2_zsl
.L2_zd:

	movq	%r8, %rax
	imulq	32(%rsp), %rax              # i * nm
	leaq	(%r12,%rax,8), %r10         # r10 = &C[i][0]

	xorq	%rdx, %rdx
.L2_k:
	movq	32(%rsp), %rax
	cmpq	%rax, %rdx
	jae	.L2_k_end

	vbroadcastsd (%r10,%rdx,8), %ymm0

	movq	%rdx, %rcx
	imulq	24(%rsp), %rcx              # k * nl
	leaq	(%rbp,%rcx,8), %rsi         # rsi = &D[k][0]
	movq	%r9, %rdi
	movq	24(%rsp), %rcx
.L2_j:
	cmpq	$4, %rcx
	jb	.L2_js
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.L2_j
.L2_js:
	testq	%rcx, %rcx
	jz	.L2_j_end
.L2_jsl:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdi), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.L2_jsl
.L2_j_end:
	incq	%rdx
	jmp	.L2_k
.L2_k_end:
	incq	%r8
	jmp	.L2_i
.L2_i_end:

	# =============== Block 3: G = E * F ===============
	# E: ni x nj (40), F: nj x nl (rbx), G: ni x nl (r13)
	xorq	%r8, %r8
.L3_i:
	cmpq	%r14, %r8
	jae	.L3_i_end

	movq	%r8, %rax
	imulq	24(%rsp), %rax              # i * nl
	leaq	(%r13,%rax,8), %r9          # r9 = &G[i][0]

	vpxor	%ymm0, %ymm0, %ymm0
	movq	%r9, %rdi
	movq	24(%rsp), %rsi
.L3_zv:
	cmpq	$4, %rsi
	jb	.L3_zs
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	jmp	.L3_zv
.L3_zs:
	testq	%rsi, %rsi
	jz	.L3_zd
.L3_zsl:
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.L3_zsl
.L3_zd:

	movq	40(%rsp), %rax
	movq	%r8, %rcx
	imulq	%r15, %rcx                  # i * nj
	leaq	(%rax,%rcx,8), %r10         # r10 = &E[i][0]

	xorq	%rdx, %rdx
.L3_k:
	cmpq	%r15, %rdx
	jae	.L3_k_end

	vbroadcastsd (%r10,%rdx,8), %ymm0

	movq	%rdx, %rcx
	imulq	24(%rsp), %rcx              # k * nl
	leaq	(%rbx,%rcx,8), %rsi         # rsi = &F[k][0]
	movq	%r9, %rdi
	movq	24(%rsp), %rcx
.L3_j:
	cmpq	$4, %rcx
	jb	.L3_js
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.L3_j
.L3_js:
	testq	%rcx, %rcx
	jz	.L3_j_end
.L3_jsl:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdi), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jnz	.L3_jsl
.L3_j_end:
	incq	%rdx
	jmp	.L3_k
.L3_k_end:
	incq	%r8
	jmp	.L3_i
.L3_i_end:

	vzeroupper
	addq	$48, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
