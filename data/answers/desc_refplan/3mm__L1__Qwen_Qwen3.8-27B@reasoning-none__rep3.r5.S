	.text
	.globl mm3
	.type mm3, @function

mm3:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	subq    $16, %rsp

	# Save stack arguments
	# Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
	# Stack: +0=0, +8=A, +16=B, +24=F, +32=C, +40=D, +48=G
	# After pushes (6 pushes = 48 bytes) and sub 16, total offset from entry rsp is 64.
	# So A is at 8+64 = 72(%rsp), B at 80(%rsp), F at 88(%rsp), C at 96(%rsp), D at 104(%rsp), G at 112(%rsp)
	# Let's just move them to known stack slots.

	movq    %rdi, 0(%rsp)     # ni
	movq    %rsi, 8(%rsp)     # nj
	movq    %rdx, 16(%rsp)    # nk
	movq    %rcx, 24(%rsp)    # nl
	movq    %r8,  32(%rsp)    # nm
	movq    %r9,  40(%rsp)    # E
	movq    72(%rsp), 48(%rsp)   # A
	movq    80(%rsp), 56(%rsp)   # B
	movq    88(%rsp), 64(%rsp)   # F
	movq    96(%rsp), 72(%rsp)   # C
	movq    104(%rsp), 80(%rsp)  # D
	movq    112(%rsp), 88(%rsp)  # G

	# ===== Phase 1: E = A * B =====
	# E(ni x nj) = A(ni x nk) * B(nk x nj)
	# p=ni, r=nk, q=nj
	movq    0(%rsp), %r15     # ni
	movq    8(%rsp), %r9      # nj
	movq    16(%rsp), %r8     # nk
	movq    40(%rsp), %r12    # E
	movq    48(%rsp), %rbx    # A
	movq    56(%rsp), %r10    # B

	xorl    %ebp, %ebp
.L1_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L1_done

	# i = ebp
	movl    %ebp, %eax
	imull   %r9d, %eax, %r11d   # r11 = i * nj
	movl    %r11d, %r11
	shlq    $3, %r11
	leaq    (%r12, %r11), %r11  # r11 = pointer to E_row

	movl    %ebp, %eax
	imull   %r8d, %eax, %r9d    # r9 = i * nk
	movl    %r9d, %r9
	shlq    $3, %r9
	leaq    (%rbx, %r9), %r9    # r9 = pointer to A_row

	# Zero E_row (nj elements)
	xorl    %esi, %esi
.L1_zero:
	cmpl    %r9d, %esi
	jge     .L1_zd
	movsd   %xmm0, 0(%r11, %rsi, 8)
	incq    %rsi
	jmp     .L1_zero
.L1_zd:

	xorl    %esi, %esi         # k
.L1_k:
	cmpl    %r8d, %esi
	jge     .L1_ie

	movsd   0(%r9, %rsi, 8), %xmm0

	xorl    %edx, %edx         # j
.L1_j:
	cmpl    %r9d, %edx
	jge     .L1_kn

	# B[k][j]: index = k * nj + j
	movl    %esi, %eax
	imull   %r9d, %eax, %r13d  # r13 = k * nj
	movl    %edx, %r14d
	addl    %r13d, %r14d
	movl    %r14d, %r14
	shlq    $3, %r14
	movsd   0(%r10, %r14), %xmm1
	mulsd   %xmm1, %xmm0
	addsd   0(%r11, %rdx, 8), %xmm0
	movsd   %xmm0, 0(%r11, %rdx, 8)
	incq    %rdx
	cmpl    %r9d, %edx
	jl      .L1_j
.L1_kn:
	incq    %rsi
	cmpl    %r8d, %esi
	jl      .L1_k
.L1_ie:
	incq    %ebp
	cmpl    %r15d, %ebp
	jl      .L1_i
.L1_done:

	# ===== Phase 2: F = C * D =====
	# F(nj x nl) = C(nj x nm) * D(nm x nl)
	# p=nj, r=nm, q=nl
	movq    8(%rsp), %r15     # nj
	movq    24(%rsp), %r8     # nl
	movq    32(%rsp), %r9     # nm
	movq    64(%rsp), %r12    # F
	movq    72(%rsp), %rbx    # C
	movq    80(%rsp), %r10    # D

	xorl    %ebp, %ebp
.L2_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L2_done

	movl    %ebp, %eax
	imull   %r8d, %eax, %r11d   # r11 = i * nl
	movl    %r11d, %r11
	shlq    $3, %r11
	leaq    (%r12, %r11), %r11  # r11 = pointer to F_row

	movl    %ebp, %eax
	imull   %r9d, %eax, %r13d   # r13 = i * nm
	movl    %r13d, %r13
	shlq    $3, %r13
	leaq    (%rbx, %r13), %r13  # r13 = pointer to C_row

	xorl    %esi, %esi
.L2_zero:
	cmpl    %r8d, %esi
	jge     .L2_zd
	movsd   %xmm0, 0(%r11, %rsi, 8)
	incq    %rsi
	jmp     .L2_zero
.L2_zd:

	xorl    %esi, %esi
.L2_k:
	cmpl    %r9d, %esi
	jge     .L2_ie

	movsd   0(%r13, %rsi, 8), %xmm0

	xorl    %edx, %edx
.L2_j:
	cmpl    %r8d, %edx
	jge     .L2_kn

	# D[k][j]: index = k * nl + j
	movl    %esi, %eax
	imull   %r8d, %eax, %r14d   # r14 = k * nl
	movl    %edx, %r13d
	addl    %r14d, %r13d
	movl    %r13d, %r13
	shlq    $3, %r13
	movsd   0(%r10, %r13), %xmm1
	mulsd   %xmm1, %xmm0
	addsd   0(%r11, %rdx, 8), %xmm0
	movsd   %xmm0, 0(%r11, %rdx, 8)
	incq    %rdx
	cmpl    %r8d, %edx
	jl      .L2_j
.L2_kn:
	incq    %rsi
	cmpl    %r9d, %esi
	jl      .L2_k
.L2_ie:
	incq    %ebp
	cmpl    %r15d, %ebp
	jl      .L2_i
.L2_done:

	# ===== Phase 3: G = E * F =====
	# G(ni x nl) = E(ni x nj) * F(nj x nl)
	# p=ni, r=nj, q=nl
	movq    0(%rsp), %r15     # ni
	movq    8(%rsp), %r8      # nj
	movq    24(%rsp), %r9     # nl
	movq    40(%rsp), %r11    # E
	movq    64(%rsp), %r12    # F
	movq    88(%rsp), %rbx    # G

	xorl    %ebp, %ebp
.L3_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L3_done

	movl    %ebp, %eax
	imull   %r9d, %eax, %r10d   # r10 = i * nl
	movl    %r10d, %r10
	shlq    $3, %r10
	leaq    (%rbx, %r10), %r10  # r10 = pointer to G_row

	movl    %ebp, %eax
	imull   %r8d, %eax, %r13d   # r13 = i * nj
	movl    %r13d, %r13
	shlq    $3, %r13
	leaq    (%r11, %r13), %r13  # r13 = pointer to E_row

	xorl    %esi, %esi
.L3_zero:
	cmpl    %r9d, %esi
	jge     .L3_zd
	movsd   %xmm0, 0(%r10, %rsi, 8)
	incq    %rsi
	jmp     .L3_zero
.L3_zd:

	xorl    %esi, %esi
.L3_k:
	cmpl    %r8d, %esi
	jge     .L3_ie

	movsd   0(%r13, %rsi, 8), %xmm0

	xorl    %edx, %edx
.L3_j:
	cmpl    %r9d, %edx
	jge     .L3_kn

	# F[k][j]: index = k * nl + j
	movl    %esi, %eax
	imull   %r9d, %eax, %r14d   # r14 = k * nl
	movl    %edx, %r13d
	addl    %r14d, %r13d
	movl    %r13d, %r13
	shlq    $3, %r13
	movsd   0(%r12, %r13), %xmm1
	mulsd   %xmm1, %xmm0
	addsd   0(%r10, %rdx, 8), %xmm0
	movsd   %xmm0, 0(%r10, %rdx, 8)
	incq    %rdx
	cmpl    %r9d, %edx
	jl      .L3_j
.L3_kn:
	incq    %rsi
	cmpl    %r8d, %esi
	jl      .L3_k
.L3_ie:
	incq    %ebp
	cmpl    %r15d, %ebp
	jl      .L3_i
.L3_done:

	# Epilogue
	addq    $16, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
.size mm3, .-mm3
