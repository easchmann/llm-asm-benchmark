	.text
	.globl mm2
	.type mm2, @function

mm2:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %rbp
	subq    $48, %rsp

	# Save alpha, beta
	movsd   %xmm0, (%rsp)
	movsd   %xmm1, 8(%rsp)

	# Save pointers to stack to avoid register conflicts
	# rsp+16 = tmp, rsp+24 = A, rsp+32 = B, rsp+40 = C, rsp+48 = D
	movq    96+8(%rsp),  16(%rsp)
	movq    96+16(%rsp), 24(%rsp)
	movq    96+24(%rsp), 32(%rsp)
	movq    96+32(%rsp), 40(%rsp)
	movq    96+40(%rsp), 48(%rsp)

	# Sizes
	movq    %rdi, %rbx     # ni
	movq    %rsi, %r15    # nj
	movq    %rdx, %r14    # nk
	movq    %rcx, %r13    # nl

	# ===== Phase 1: tmp = alpha * A * B =====
	testq   %rbx, %rbx
	je      .Lphase2

	xorl    %r8d, %r8d     # i = 0

.Lp1_i:
	# row_A = A + i * nk * 8
	movq    24(%rsp), %rax  # A
	movq    %r14, %rcx
	imulq   %r8, %rcx
	shlq    $3, %rcx
	addq    %rax, %rcx

	# row_tmp = tmp + i * nj * 8
	movq    16(%rsp), %rax
	movq    %r15, %rdx
	imulq   %r8, %rdx
	shlq    $3, %rdx
	addq    %rax, %rdx

	# j loop
	xorl    %esi, %esi     # j = 0

.Lp1_j:
	movq    %r15, %rax
	cmpq    %rax, %rsi
	jae     .Lp1_j_done

	# scalar: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
	movsd   (%rsp), %xmm0  # alpha
	vxorpd  %xmm1, %xmm1, %xmm1
	xorl    %edx, %edx     # k = 0

.Lp1_k:
	# A[i][k]
	leaq    (, %rdx, 8), %rax
	addq    %rcx, %rax
	movsd   (%rax), %xmm2

	# B[k][j]
	movq    %r15, %r8
	imulq   %rdx, %r8
	addq    %rsi, %r8
	shlq    $3, %r8
	movq    32(%rsp), %r9
	addq    %r9, %r8
	movsd   (%r8), %xmm3

	vmulsd  %xmm2, %xmm3, %xmm3
	vmulsd  %xmm0, %xmm3, %xmm3
	vaddsd  %xmm3, %xmm1, %xmm1

	incq    %rdx
	movq    %r14, %r8
	cmpq    %r8, %rdx
	jb      .Lp1_k

	# Store
	leaq    (, %rsi, 8), %rax
	addq    %rdx, %rax
	movsd   %xmm1, (%rax)

	incq    %rsi
	jmp     .Lp1_j

.Lp1_j_done:
	incq    %r8
	movq    %rbx, %rax
	cmpq    %rax, %r8
	jb      .Lp1_i

.Lphase2:
	testq   %rbx, %rbx
	je      .Lend

	xorl    %r8d, %r8d     # i = 0

.Lp2_i:
	# row_tmp = tmp + i * nj * 8
	movq    16(%rsp), %rax
	movq    %r15, %rcx
	imulq   %r8, %rcx
	shlq    $3, %rcx
	addq    %rax, %rcx

	# row_D = D + i * nl * 8
	movq    48(%rsp), %rax
	movq    %r13, %rdx
	imulq   %r8, %rdx
	shlq    $3, %rdx
	addq    %rax, %rdx

	# j loop
	xorl    %esi, %esi     # j = 0

.Lp2_j:
	movq    %r13, %rax
	cmpq    %rax, %rsi
	jae     .Lp2_j_done

	# D[i][j] *= beta
	leaq    (, %rsi, 8), %rax
	addq    %rdx, %rax
	movsd   8(%rsp), %xmm1
	movsd   (%rax), %xmm2
	vmulsd  %xmm1, %xmm2, %xmm2
	movsd   %xmm2, (%rax)

	# += sum_k tmp[i][k] * C[k][j]
	vxorpd  %xmm1, %xmm1, %xmm1
	xorl    %edx, %edx     # k = 0

.Lp2_k:
	# tmp[i][k]
	leaq    (, %rdx, 8), %rax
	addq    %rcx, %rax
	movsd   (%rax), %xmm2

	# C[k][j]
	movq    %r13, %r8
	imulq   %rdx, %r8
	addq    %rsi, %r8
	shlq    $3, %r8
	movq    40(%rsp), %r9
	addq    %r9, %r8
	movsd   (%r8), %xmm3

	vmulsd  %xmm2, %xmm3, %xmm3
	vaddsd  %xmm3, %xmm1, %xmm1

	incq    %rdx
	movq    %r15, %r8
	cmpq    %r8, %rdx
	jb      .Lp2_k

	# Add to D[i][j]
	leaq    (, %rsi, 8), %rax
	addq    %rdx, %rax
	movsd   (%rax), %xmm2
	vaddsd  %xmm1, %xmm2, %xmm2
	movsd   %xmm2, (%rax)

	incq    %rsi
	jmp     .Lp2_j

.Lp2_j_done:
	incq    %r8
	movq    %rbx, %rax
	cmpq    %rax, %r8
	jb      .Lp2_i

.Lend:
	addq    $48, %rsp
	popl    %rbp
	popl    %r11
	popl    %r10
	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popl    %rbx
	ret

	.size mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
