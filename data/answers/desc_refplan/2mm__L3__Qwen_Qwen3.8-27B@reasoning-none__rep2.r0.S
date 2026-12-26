	.file	"mm2.s"
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%rbp  # 7 pushes? No, let's use 6.
	# Let's use: push %rbp, %r15, %r14, %r13, %r12, %rbx
	# That's 6.
	# Re-do:
	popq	%rbp
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	pushq	%rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Save alpha, beta
	movsd	%xmm0, %xmm2
	movsd	%xmm1, %xmm3

	# Load pointers
	movq	56(%rsp), %r10   # B
	movq	64(%rsp), %r11   # C
	movq	72(%rsp), %r12   # D

	# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A

	# Phase 1: tmp = alpha * A * B
	movq	$0, %rbx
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
	# Zero tmp[i]
	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, %rbp
	shrq	$2, %rbp
	movq	$0, %r15
	movq	%r13, %r10
	vpxor	%ymm0, %ymm0
.Lp1_zv:
	cmpq	%rbp, %r15
	jge	.Lp1_zs
	vmovupd	%ymm0, (%r10)
	addq	$32, %r10
	addq	$1, %r15
	jmp	.Lp1_zv
.Lp1_zs:
	movq	%rsi, %rax
	andq	$3, %rax
	movq	$0, %r15
.Lp1_zsl:
	cmpq	%rax, %r15
	jge	.Lp1_zd
	movsd	$(0.0), (%r10)
	addq	$8, %r10
	addq	$1, %r15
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
	vmulsd	%xmm2, %xmm0
	movsd	%xmm0, %xmm1  # save s
	# B[k] row
	movq	%rbp, %rax
	imulq	%rsi, %rax
	shlq	$3, %rax
	addq	%r10, %rax    # r10 is B? No, r10 was used. Let's reload B.
	# Let's use r11 for B in phase 1? No, r11 is C.
	# Let's use a temp register.
	movq	56(%rsp), %r11  # B (temp)
	addq	%rax, %r11
	# j loop: tmp[i][j] += s * B[k][j]
	vbroadcastsd	%xmm1, %ymm0
	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, %rbp
	shrq	$2, %rbp
	movq	$0, %r15
	movq	%r13, %r10  # tmp row
	movq	%r11, %rax  # B row
.Lp1_jv:
	cmpq	%rbp, %r15
	jge	.Lp1_js
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1
	vmovupd	(%r10), %ymm2
	vaddpd	%ymm1, %ymm2
	vmovupd	%ymm2, (%r10)
	addq	$32, %r10
	addq	$32, %rax
	addq	$1, %r15
	jmp	.Lp1_jv
.Lp1_js:
	movq	%rsi, %rax
	andq	$3, %rax
	movq	$0, %r15
.Lp1_jsl:
	cmpq	%rax, %r15
	jge	.Lp1_jd
	movsd	(%rax), %xmm2
	vmulsd	%xmm1, %xmm2
	movsd	(%r10), %xmm1
	vaddsd	%xmm2, %xmm1
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	addq	$8, %rax
	addq	$1, %r15
	jmp	.Lp1_jsl
.Lp1_jd:
	addq	$1, %rbp
	jmp	.Lp1_k
.Lp1_kd:
	addq	$1, %rbx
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
	vbroadcastsd	%xmm3, %ymm0
	movq	%rcx, %rax
	andq	$-4, %rax
	movq	%rax, %rbp
	shrq	$2, %rbp
	movq	$0, %r15
	movq	%r14, %r10
.Lp2_sv:
	cmpq	%rbp, %r15
	jge	.Lp2_ss
	vmovupd	(%r10), %ymm1
	vmulpd	%ymm0, %ymm1
	vmovupd	%ymm1, (%r10)
	addq	$32, %r10
	addq	$1, %r15
	jmp	.Lp2_sv
.Lp2_ss:
	movq	%rcx, %rax
	andq	$3, %rax
	movq	$0, %r15
.Lp2_ssl:
	cmpq	%rax, %r15
	jge	.Lp2_sd
	movsd	(%r10), %xmm1
	vmulsd	%xmm3, %xmm1
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	addq	$1, %r15
	jmp	.Lp2_ssl
.Lp2_sd:
	# j loop: D[i][l] += tmp[i][j] * C[j][l]
	movq	$0, %rbp
.Lp2_j:
	cmpq	%rsi, %rbp
	jge	.Lp2_jd
	# t = tmp[i][j]
	movq	%rbp, %rax
	shlq	$3, %rax
	addq	%r13, %rax
	movsd	(%rax), %xmm0
	# C[j] row
	movq	%rbp, %rax
	imulq	%rcx, %rax
	shlq	$3, %rax
	movq	64(%rsp), %r11  # C
	addq	%rax, %r11
	vbroadcastsd	%xmm0, %ymm0
	movq	%rcx, %rax
	andq	$-4, %rax
	movq	%rax, %rbp
	shrq	$2, %rbp
	movq	$0, %r15
	movq	%r14, %r10  # D row
	movq	%r11, %rax  # C row
.Lp2_lv:
	cmpq	%rbp, %r15
	jge	.Lp2_ls
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1
	vmovupd	(%r10), %ymm2
	vaddpd	%ymm1, %ymm2
	vmovupd	%ymm2, (%r10)
	addq	$32, %r10
	addq	$32, %rax
	addq	$1, %r15
	jmp	.Lp2_lv
.Lp2_ls:
	movq	%rcx, %rax
	andq	$3, %rax
	movq	$0, %r15
.Lp2_lsl:
	cmpq	%rax, %r15
	jge	.Lp2_ld
	movsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm2
	movsd	(%r10), %xmm1
	vaddsd	%xmm2, %xmm1
	movsd	%xmm1, (%r10)
	addq	$8, %r10
	addq	$8, %rax
	addq	$1, %r15
	jmp	.Lp2_lsl
.Lp2_ld:
	addq	$1, %rbp
	jmp	.Lp2_j
.Lp2_jd:
	addq	$1, %rbx
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret
	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
