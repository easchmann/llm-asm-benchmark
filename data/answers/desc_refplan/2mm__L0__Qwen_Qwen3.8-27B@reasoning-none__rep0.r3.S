	.file	"mm2.S"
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

	# r10 = B, r11 = C, r12 = D
	# r13 = nj, r14 = nk, r15 = ni, rbp = nl
	movq	48(%rsp), %r10
	movq	56(%rsp), %r11
	movq	64(%rsp), %r12
	movq	%rdi, %r15
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %rbp

	vbroadcastsd	%xmm0, %ymm0
	vbroadcastsd	%xmm1, %ymm1

	# ===== Phase 1: tmp = alpha * A * B =====
	movq	$0, %rbx
.Lp1_i:
	cmpq	%r15, %rbx
	jge	.Lp1_done

	# rdi = &tmp[i*nj], rsi = &A[i*nk]
	movq	%rbx, %rax
	imulq	%r13, %rax
	leaq	(,%rax,8), %rax
	addq	%r8, %rax
	movq	%rax, %rdi
	movq	%rbx, %rax
	imulq	%r14, %rax
	leaq	(,%rax,8), %rax
	addq	%r9, %rax
	movq	%rax, %rsi

	# Zero tmp row
	vpxor	%ymm4, %ymm4
	movq	%r13, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %rcx
	movq	%rdi, %rax
.Lp1_zv:
	cmpq	$0, %rcx
	jle	.Lp1_zv_done
	vmovupd	%ymm4, (%rax)
	addq	$32, %rax
	decq	%rcx
	jmp	.Lp1_zv
.Lp1_zv_done:
	movq	%r13, %rax
	andq	$-4, %rax
	addq	%rax, %rdi
	movq	%r13, %rax
	andq	$3, %rax
	movq	%rax, %rcx
.Lp1_zs:
	cmpq	$0, %rcx
	jle	.Lp1_zs_done
	vmovupd	%ymm4, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jmp	.Lp1_zs
.Lp1_zs_done:

	# r12 = tmp_row base
	movq	%rdi, %rax
	movq	%r13, %rcx
	andq	$-4, %rcx
	subq	%rcx, %rax
	movq	%rax, %r12

	# k loop
	movq	$0, %rax
.Lp1_k:
	cmpq	%r14, %rax
	jge	.Lp1_k_done

	# s = alpha * A[i][k]
	vmovsd	(%rsi,%rax,8), %xmm5
	vmulsd	%ymm0, %xmm5, %xmm5
	vbroadcastsd	%xmm5, %ymm5

	# B_row = B + k * nj
	movq	%rax, %rcx
	imulq	%r13, %rcx
	leaq	(,%rcx,8), %rcx
	addq	%r10, %rcx

	# Vector part
	movq	%r13, %rbx
	andq	$-4, %rbx
	shrq	$2, %rbx
	movq	%r12, %rdi
	movq	%rcx, %rsi
.Lp1_jv:
	cmpq	$0, %rbx
	jle	.Lp1_jv_done
	vmovupd	(%rsi), %ymm3
	vmulsd	%ymm5, %ymm3, %ymm3
	vaddsd	(%rdi), %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	decq	%rbx
	jmp	.Lp1_jv
.Lp1_jv_done:

	# Scalar tail
	movq	%r13, %rax
	andq	$-4, %rax
	addq	%rax, %r12
	movq	%r13, %rax
	andq	$3, %rax
	movq	%rax, %rcx
.Lp1_js:
	cmpq	$0, %rcx
	jle	.Lp1_js_done
	vmovupd	(%rsi), %xmm3
	vmulsd	%ymm5, %xmm3, %xmm3
	vaddsd	(%r12), %xmm3, %xmm3
	vmovupd	%xmm3, (%r12)
	addq	$8, %r12
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lp1_js
.Lp1_js_done:

	addq	$1, %rax
	jmp	.Lp1_k
.Lp1_k_done:

	addq	$1, %rbx
	jmp	.Lp1_i
.Lp1_done:

	# ===== Phase 2: D = beta * D + tmp * C =====
	movq	$0, %rbx
.Lp2_i:
	cmpq	%r15, %rbx
	jge	.Lp2_done

	# rdi = &tmp[i*nj], rsi = &D[i*nl]
	movq	%rbx, %rax
	imulq	%r13, %rax
	leaq	(,%rax,8), %rax
	addq	%r8, %rax
	movq	%rax, %rdi
	movq	%rbx, %rax
	imulq	%rbp, %rax
	leaq	(,%rax,8), %rax
	addq	%r12, %rax
	movq	%rax, %rsi

	# Scale D_row by beta
	movq	%rbp, %rax
	andq	$-4, %rax
	shrq	$2, %rax
	movq	%rax, %rcx
	movq	%rsi, %rax
.Lp2_sv:
	cmpq	$0, %rcx
	jle	.Lp2_sv_done
	vmulsd	%ymm1, (%rax), %ymm3
	vmovupd	%ymm3, (%rax)
	addq	$32, %rax
	decq	%rcx
	jmp	.Lp2_sv
.Lp2_sv_done:
	movq	%rbp, %rax
	andq	$-4, %rax
	addq	%rax, %rsi
	movq	%rbp, %rax
	andq	$3, %rax
	movq	%rax, %rcx
.Lp2_ss:
	cmpq	$0, %rcx
	jle	.Lp2_ss_done
	vmulsd	%ymm1, (%rsi), %xmm3
	vmovupd	%xmm3, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lp2_ss
.Lp2_ss_done:

	# j loop
	movq	$0, %rax
.Lp2_j:
	cmpq	%r13, %rax
	jge	.Lp2_j_done

	# tmp_val = tmp[i][j]
	vmovsd	(%rdi,%rax,8), %xmm5
	vbroadcastsd	%xmm5, %ymm5

	# C_row = C + j * nl
	movq	%rax, %rcx
	imulq	%rbp, %rcx
	leaq	(,%rcx,8), %rcx
	addq	%r11, %rcx

	# Vector part
	movq	%rbp, %rbx
	andq	$-4, %rbx
	shrq	$2, %rbx
	movq	%rsi, %rdi
	movq	%rcx, %rsi
.Lp2_lv:
	cmpq	$0, %rbx
	jle	.Lp2_lv_done
	vmovupd	(%rsi), %ymm3
	vmulsd	%ymm5, %ymm3, %ymm3
	vaddsd	(%rdi), %ymm3, %ymm3
	vmovupd	%ymm3, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	decq	%rbx
	jmp	.Lp2_lv
.Lp2_lv_done:

	# Scalar tail
	movq	%rbp, %rax
	andq	$-4, %rax
	addq	%rax, %rsi
	movq	%rbp, %rax
	andq	$3, %rax
	movq	%rax, %rcx
.Lp2_ls:
	cmpq	$0, %rcx
	jle	.Lp2_ls_done
	vmovupd	(%rsi), %xmm3
	vmulsd	%ymm5, %xmm3, %xmm3
	vaddsd	(%rdi), %xmm3, %xmm3
	vmovupd	%xmm3, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lp2_ls
.Lp2_ls_done:

	addq	$1, %rax
	jmp	.Lp2_j
.Lp2_j_done:

	addq	$1, %rbx
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
