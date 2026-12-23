	.file	"mm2.s"
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# At this point, 8 registers have been pushed (64 bytes).
	# B is at 64(%rsp), C at 72(%rsp), D at 80(%rsp)
	movq	64(%rsp), %r10   # r10 = B
	movq	72(%rsp), %r11   # r11 = C
	movq	80(%rsp), %r12   # r12 = D

	# Save alpha and beta
	movsd	%xmm0, %xmm10
	movsd	%xmm1, %xmm11

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
	# r10=B, r11=C, r12=D

	# Phase 1: tmp = alpha * A * B
	movq	$0, %rbx          # i
.Lp1_i:
	cmpq	%rdi, %rbx
	jge	.Lp1_done

	# r13 = &tmp[i]
	movq	%rbx, %r13
	imulq	%rsi, %r13
	shlq	$3, %r13
	addq	%r8, %r13

	# r14 = &A[i]
	movq	%rbx, %r14
	imulq	%rdx, %r14
	shlq	$3, %r14
	addq	%r9, %r14

	# Zero tmp[i] row
	movq	%rsi, %rax
	andq	$-4, %rax
	shrq	$2, %rax           # number of 4-element vectors
	movq	%rax, %r15
	movq	%r13, %r10
	vpxor	%ymm0, %ymm0, %ymm0
.Lp1_zv:
	testq	%r15, %r15
	jz	.Lp1_zs
	vmovupd	%ymm0, (%r10)
	addq	$32, %r10
	decq	%r15
	jmp	.Lp1_zv
.Lp1_zs:
	movq	%rsi, %rax
	andq	$3, %rax
	movq	%rax, %r15
	vpxor	%xmm1, %xmm1, %xmm1
.Lp1_zsl:
	testq	%r15, %r15
	jz	.Lp1_zd
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	decq	%r15
	jmp	.Lp1_zsl
.Lp1_zd:

	# k loop
	movq	$0, %rbp
.Lp1_k:
	cmpq	%rdx, %rbp
	jge	.Lp1_kd

	# s = alpha * A[i][k]
	movq	%rbp, %rax
	shlq	$3, %rax
	addq	%r14, %rax
	movsd	(%rax), %xmm0
	vmulsd	%xmm10, %xmm0, %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# B[k] row
	movq	%rbp, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	addq	%r10, %rax
	movq	%rax, %r14

	# j loop: tmp[i][j] += s * B[k][j]
	movq	%rsi, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %r15
	movq	%r13, %r10
	movq	%r14, %r11
.Lp1_jv:
	testq	%r15, %r15
	jz	.Lp1_js
	vmovupd	(%r11), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r10), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10)
	addq	$32, %r10
	addq	$32, %r11
	decq	%r15
	jmp	.Lp1_jv
.Lp1_js:
	movq	%rsi, %rax
	andq	$3, %rax
	movq	%rax, %r15
.Lp1_jsl:
	testq	%r15, %r15
	jz	.Lp1_jd
	movsd	(%r11), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	movsd	(%r10), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, (%r10)
	addq	$8, %r10
	addq	$8, %r11
	decq	%r15
	jmp	.Lp1_jsl
.Lp1_jd:
	incq	%rbp
	jmp	.Lp1_k
.Lp1_kd:
	incq	%rbx
	jmp	.Lp1_i
.Lp1_done:

	# Phase 2: D = beta * D + tmp * C
	movq	$0, %rbx
.Lp2_i:
	cmpq	%rdi, %rbx
	jge	.Lp2_done

	# r13 = &tmp[i]
	movq	%rbx, %r13
	imulq	%rsi, %r13
	shlq	$3, %r13
	addq	%r8, %r13

	# r14 = &D[i]
	movq	%rbx, %r14
	imulq	%rcx, %r14
	shlq	$3, %r14
	addq	%r12, %r14

	# Scale D[i] by beta
	vbroadcastsd	%xmm11, %ymm0
	movq	%rcx, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %r15
	movq	%r14, %r10
.Lp2_sv:
	testq	%r15, %r15
	jz	.Lp2_ss
	vmovupd	(%r10), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %r10
	decq	%r15
	jmp	.Lp2_sv
.Lp2_ss:
	movq	%rcx, %rax
	andq	$3, %rax
	movq	%rax, %r15
.Lp2_ssl:
	testq	%r15, %r15
	jz	.Lp2_sd
	movsd	(%r10), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	decq	%r15
	jmp	.Lp2_ssl
.Lp2_sd:

	# j loop
	movq	$0, %rbp
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_jd

	# t = tmp[i][j]
	movq	%rbp, %rax
	shlq	$3, %rax
	addq	%r13, %rax
	movsd	(%rax), %xmm0
	vbroadcastsd	%xmm0, %ymm0

	# C[j] row
	movq	%rbp, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	movq	%rax, %r14

	# D row pointer
	movq	%r14, %r10  # r14 is C[j], but we need D[i]
	# Actually we need to reload D[i]
	movq	%rbx, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	addq	%r12, %rax
	movq	%rax, %r10

	# l loop
	movq	%rcx, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %r15
	movq	%r14, %r11
.Lp2_lv:
	testq	%r15, %r15
	jz	.Lp2_ls
	vmovupd	(%r11), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r10), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r10)
	addq	$32, %r10
	addq	$32, %r11
	decq	%r15
	jmp	.Lp2_lv
.Lp2_ls:
	movq	%rcx, %rax
	andq	$3, %rax
	movq	%rax, %r15
.Lp2_lsl:
	testq	%r15, %r15
	jz	.Lp2_ld
	movsd	(%r11), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	movsd	(%r10), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, (%r10)
	addq	$8, %r10
	addq	$8, %r11
	decq	%r15
	jmp	.Lp2_lsl
.Lp2_ld:
	incq	%rbp
	jmp	.Lp2_j
.Lp2_jd:
	incq	%rbx
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
