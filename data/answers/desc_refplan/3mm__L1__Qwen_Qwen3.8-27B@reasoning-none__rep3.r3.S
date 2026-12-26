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
	movq    72(%rsp), %rbx     # rbx = A
	movq    80(%rsp), %r10     # r10 = B
	movq    88(%rsp), %r11     # r11 = F
	movq    96(%rsp), %r12     # r12 = C
	movq    104(%rsp), %r13    # r13 = D
	movq    112(%rsp), %r14    # r14 = G
	movq    %rbx, 64(%rsp)     # save A
	movq    %r10, 72(%rsp)     # save B
	movq    %r11, 80(%rsp)     # save F
	movq    %r12, 88(%rsp)     # save C
	movq    %r13, 96(%rsp)     # save D
	movq    %r14, 104(%rsp)    # save G

	# ===== Phase 1: E = A * B =====
	# E(ni x nj) = A(ni x nk) * B(nk x nj)
	movq    16(%rsp), %r15     # r15 = ni
	movq    24(%rsp), %r9      # r9 = nj (temporarily)
	movq    32(%rsp), %r8      # r8 = nk
	movq    56(%rsp), %r12     # r12 = E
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
	imull   %r9d, %eax, %r11   # r11 = i * nj
	leaq    (%r12, %r11, 8), %r11  # r11 = pointer to E_row
	movl    %ebp, %eax
	imull   %r8d, %eax, %r9    # r9 = i * nk
	leaq    (%rbx, %r9, 8), %r9    # r9 = pointer to A_row

	# Zero E_row
	xorl    %esi, %esi
.L1_zero:
	cmpl    %r12d, %esi        # wait, r12 is E pointer now, we need nj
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
	movq    %r15, %rax         # temporary, will reload
	# Actually, let me rethink register allocation
	jge     .L1_kn

	# B[k][j]: index = k * nj + j
	movl    %esi, %eax
	imull   %r15d, %eax, %r13  # r13 = k * nj (using r15=nj? No, r15=ni)
	movl    %edx, %eax
	leaq    (%r13, %rax, 8), %r13
	movsd   0(%r10, %r13, 8), %xmm1
	mulsd   %xmm1, %xmm0
	addsd   0(%r11, %rdx, 8), %xmm0
	movsd   %xmm0, 0(%r11, %rdx, 8)
	incq    %rdx
	movq    24(%rsp), %rax     # reload nj
	cmpl    %eax, %edx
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

	# Restore nj to a register for Phase 2
	movq    24(%rsp), %r15     # r15 = nj

	# ===== Phase 2: F = C * D =====
	# F(nj x nl) = C(nj x nm) * D(nm x nl)
	movq    40(%rsp), %r8      # r8 = nl
	movq    48(%rsp), %r9      # r9 = nm
	movq    80(%rsp), %r12     # r12 = F
	movq    88(%rsp), %rbx     # rbx = C
	movq    96(%rsp), %r10     # r10 = D

	xorl    %ebp, %ebp
.L2_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L2_done

	movl    %ebp, %eax
	imull   %r8d, %eax, %r11   # r11 = i * nl
	leaq    (%r12, %r11, 8), %r11  # r11 = pointer to F_row
	movl    %ebp, %eax
	imull   %r9d, %eax, %r13   # r13 = i * nm
	leaq    (%rbx, %r13, 8), %r13  # r13 = pointer to C_row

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
	imull   %r8d, %eax, %r14   # r14 = k * nl
	movl    %edx, %eax
	leaq    (%r14, %rax, 8), %r14
	movsd   0(%r10, %r14, 8), %xmm1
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
	movq    16(%rsp), %r15     # r15 = ni
	movq    24(%rsp), %r8      # r8 = nj
	movq    40(%rsp), %r9      # r9 = nl
	movq    56(%rsp), %r11     # r11 = E
	movq    80(%rsp), %r12     # r12 = F
	movq    104(%rsp), %rbx    # rbx = G

	xorl    %ebp, %ebp
.L3_i:
	movl    %r15d, %eax
	cmpl    %eax, %ebp
	jge     .L3_done

	movl    %ebp, %eax
	imull   %r9d, %eax, %r10   # r10 = i * nl
	leaq    (%rbx, %r10, 8), %r10  # r10 = pointer to G_row
	movl    %ebp, %eax
	imull   %r8d, %eax, %r13   # r13 = i * nj
	leaq    (%r11, %r13, 8), %r13  # r13 = pointer to E_row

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
	imull   %r9d, %eax, %r14   # r14 = k * nl
	movl    %edx, %eax
	leaq    (%r14, %rax, 8), %r14
	movsd   0(%r12, %r14, 8), %xmm1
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
