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
	pushq   %r10
	pushq   %r11
	subq    $16, %rsp

	# Stack layout (current rsp):
	# +0..15: padding
	# +16: ni
	# +24: nj
	# +32: nk
	# +40: nl
	# +48: nm
	# +56: E
	# +64: A
	# +72: B
	# +80: F
	# +88: C
	# +96: D
	# +104: G

	movq    %rdi, 16(%rsp)     # ni
	movq    %rsi, 24(%rsp)     # nj
	movq    %rdx, 32(%rsp)     # nk
	movq    %rcx, 40(%rsp)     # nl
	movq    %r8,  48(%rsp)     # nm
	movq    %r9,  56(%rsp)     # E
	movq    72(%rsp), %rax     # A
	movq    80(%rsp), %rcx     # B
	movq    88(%rsp), %r10     # F
	movq    96(%rsp), %r11     # C
	movq    104(%rsp), %r12    # D
	movq    112(%rsp), %r13    # G
	movq    %rax, 64(%rsp)     # save A
	movq    %rcx, 72(%rsp)     # save B
	movq    %r10, 80(%rsp)     # save F
	movq    %r11, 88(%rsp)     # save C
	movq    %r12, 96(%rsp)     # save D
	movq    %r13, 104(%rsp)    # save G

	# ===== Phase 1: E = A * B =====
	# E(ni x nj) = A(ni x nk) * B(nk x nj)
	movq    16(%rsp), %r15     # r15 = ni
	movq    24(%rsp), %r14     # r14 = nj
	movq    32(%rsp), %r13     # r13 = nk
	movq    56(%rsp), %r9      # r9 = E
	movq    64(%rsp), %rbx     # rbx = A
	movq    72(%rsp), %r10     # r10 = B

	xorl    %ebp, %ebp
.L1_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L1_done

	# E_row = E + i * nj
	# A_row = A + i * nk
	movl    %ebp, %eax
	imull   %r14d, %eax, %r12  # r12 = i * nj
	leaq    (%r9, %r12, 8), %r12
	movl    %ebp, %eax
	imull   %r13d, %eax, %r8   # r8 = i * nk
	leaq    (%rbx, %r8, 8), %r8

	# Zero E_row
	xorl    %esi, %esi
.L1_zero:
	cmpl    %r14d, %esi
	jge     .L1_zd
	movsd   %xmm0, 0(%r12, %rsi, 8)
	incq    %rsi
	jmp     .L1_zero
.L1_zd:

	xorl    %esi, %esi         # k
.L1_k:
	cmpl    %r13d, %esi
	jge     .L1_ie

	movsd   0(%r8, %rsi, 8), %xmm0

	xorl    %edx, %edx         # j
.L1_j:
	cmpl    %r14d, %edx
	jge     .L1_kn

	# B[k][j]: index = k * nj + j
	movl    %esi, %eax
	imull   %r14d, %eax, %r11  # r11 = k * nj
	movl    %edx, %eax
	leaq    (%r11, %rax, 8), %r11
	movsd   0(%r10, %r11, 8), %xmm1
	mulsd   %xmm1, %xmm0
	addsd   0(%r12, %rdx, 8), %xmm0
	movsd   %xmm0, 0(%r12, %rdx, 8)
	incq    %rdx
	cmpl    %r14d, %edx
	jl      .L1_j
.L1_kn:
	incq    %rsi
	cmpl    %r13d, %esi
	jl      .L1_k
.L1_ie:
	incq    %ebp
	cmpl    %r15d, %ebp
	jl      .L1_i
.L1_done:

	# ===== Phase 2: F = C * D =====
	# F(nj x nl) = C(nj x nm) * D(nm x nl)
	movq    24(%rsp), %r15     # r15 = nj
	movq    40(%rsp), %r14     # r14 = nl
	movq    48(%rsp), %r13     # r13 = nm
	movq    80(%rsp), %r10     # r10 = F
	movq    88(%rsp), %r11     # r11 = C
	movq    96(%rsp), %r12     # r12 = D

	xorl    %ebp, %ebp
.L2_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L2_done

	movl    %ebp, %eax
	imull   %r14d, %eax, %r8   # r8 = i * nl
	leaq    (%r10, %r8, 8), %r8
	movl    %ebp, %eax
	imull   %r13d, %eax, %r9   # r9 = i * nm
	leaq    (%r11, %r9, 8), %r9

	xorl    %esi, %esi
.L2_zero:
	cmpl    %r14d, %esi
	jge     .L2_zd
	movsd   %xmm0, 0(%r8, %rsi, 8)
	incq    %rsi
	jmp     .L2_zero
.L2_zd:

	xorl    %esi, %esi
.L2_k:
	cmpl    %r13d, %esi
	jge     .L2_ie

	movsd   0(%r9, %rsi, 8), %xmm0

	xorl    %edx, %edx
.L2_j:
	cmpl    %r14d, %edx
	jge     .L2_kn

	movl    %esi, %eax
	imull   %r14d, %eax, %r15  # r15 = k * nl (clobber r15 temporarily)
	movl    %edx, %eax
	leaq    (%r15, %rax, 8), %r15
	movsd   0(%r12, %r15, 8), %xmm1
	mulsd   %xmm1, %xmm0
	addsd   0(%r8, %rdx, 8), %xmm0
	movsd   %xmm0, 0(%r8, %rdx, 8)
	incq    %rdx
	cmpl    %r14d, %edx
	jl      .L2_j
.L2_kn:
	incq    %rsi
	cmpl    %r13d, %esi
	jl      .L2_k
.L2_ie:
	# Restore r15
	movq    24(%rsp), %r15
	incq    %ebp
	cmpl    %r15d, %ebp
	jl      .L2_i
.L2_done:

	# ===== Phase 3: G = E * F =====
	# G(ni x nl) = E(ni x nj) * F(nj x nl)
	movq    16(%rsp), %r15     # r15 = ni
	movq    40(%rsp), %r14     # r14 = nl
	movq    24(%rsp), %r13     # r13 = nj
	movq    56(%rsp), %r9      # r9 = E
	movq    80(%rsp), %r10     # r10 = F
	movq    104(%rsp), %r13    # r13 = G (clobber nj!)
	movq    24(%rsp), %r12     # r12 = nj (restore)

	xorl    %ebp, %ebp
.L3_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L3_done

	movl    %ebp, %eax
	imull   %r14d, %eax, %r11  # r11 = i * nl
	leaq    (%r13, %r11, 8), %r11
	movl    %ebp, %eax
	imull   %r12d, %eax, %r8   # r8 = i * nj
	leaq    (%r9, %r8, 8), %r8

	xorl    %esi, %esi
.L3_zero:
	cmpl    %r14d, %esi
	jge     .L3_zd
	movsd   %xmm0, 0(%r11, %rsi, 8)
	incq    %rsi
	jmp     .L3_zero
.L3_zd:

	xorl    %esi, %esi
.L3_k:
	cmpl    %r12d, %esi
	jge     .L3_ie

	movsd   0(%r8, %rsi, 8), %xmm0

	xorl    %edx, %edx
.L3_j:
	cmpl    %r14d, %edx
	jge     .L3_kn

	movl    %esi, %eax
	imull   %r14d, %eax, %r15  # r15 = k * nl
	movl    %edx, %eax
	leaq    (%r15, %rax, 8), %r15
	movsd   0(%r10, %r15, 8), %xmm1
	mulsd   %xmm1, %xmm0
	addsd   0(%r11, %rdx, 8), %xmm0
	movsd   %xmm0, 0(%r11, %rdx, 8)
	incq    %rdx
	cmpl    %r14d, %edx
	jl      .L3_j
.L3_kn:
	incq    %rsi
	cmpl    %r12d, %esi
	jl      .L3_k
.L3_ie:
	incq    %ebp
	cmpl    %r15d, %ebp
	jl      .L3_i
.L3_done:

	# Epilogue
	addq    $16, %rsp
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
.size mm3, .-mm3
