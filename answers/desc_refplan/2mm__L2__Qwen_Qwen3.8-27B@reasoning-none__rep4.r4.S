	.text
	.globl mm2
	.p2align 4

# mm2(ni, nj, nk, nl, alpha, beta, tmp, A, B, C, D)
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
# xmm0=alpha, xmm1=beta
# B, C, D are on the stack (7th, 8th, 9th args)

mm2:
	# Save callee-saved registers
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbx
	movq    %rsp, %rbp

	# After 6 pushes (48 bytes):
	# rbp+0  = saved rbp
	# rbp+8  = saved r12
	# rbp+16 = saved r13
	# rbp+24 = saved r14
	# rbp+32 = saved r15
	# rbp+40 = saved rbx
	# rbp+48 = return address
	# rbp+56 = B (7th arg, 64-bit)
	# rbp+64 = C (8th arg, 64-bit)
	# rbp+72 = D (9th arg, 64-bit)

	# Load B, C, D from stack
	movq    56(%rbp), %r10    # r10 = B
	movq    64(%rbp), %r11    # r11 = C
	movq    72(%rbp), %r12    # r12 = D

	# Save input parameters in callee-saved registers
	movq    %rdi, %rbx        # rbx = ni
	movq    %rsi, %r13        # r13 = nj
	movq    %rdx, %r14        # r14 = nk
	movq    %rcx, %r15        # r15 = nl
	movq    %r8, %r12         # Wait, r12 = D. Let me use a different register.
	# Actually, let me save tmp in a register. r8 is caller-saved.
	# Let me use: r10=B, r11=C, r12=D, rbx=ni, r13=nj, r14=nk, r15=nl
	# tmp is in r8, A is in r9
	# I need to save A and tmp somewhere. Let me save them on the stack or use other regs.
	# Available callee-saved: r12 (D), r13 (nj), r14 (nk), r15 (nl), rbx (ni)
	# I need: B, C, D, ni, nj, nk, nl, A, tmp
	# That's 9 values. I have r10, r11, r12, r13, r14, r15, rbx = 7 registers.
	# I can save A and tmp on the stack.

	# Save A and tmp on the stack
	movq    %r9, 80(%rbp)     # A
	movq    %r8, 88(%rbp)     # tmp

	# Broadcast alpha and beta
	vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
	vbroadcastsd %xmm1, %ymm3  # ymm3 = beta

	# Precompute aligned values
	# nj_aligned4 = nj & ~3
	movq    %r13, %rax
	andq    $-4, %rax
	movq    %rax, 96(%rbp)     # nj_aligned4

	# nl_aligned4 = nl & ~3
	movq    %r15, %rax
	andq    $-4, %rax
	movq    %rax, 104(%rbp)    # nl_aligned4

	# ===== Phase 1: tmp = alpha * A * B =====
	# For each row i of tmp:
	#   Zero tmp[i]
	#   For each k: s = alpha * A[i][k]; tmp[i][j] += s * B[k][j] for all j

	xorl    %ecx, %ecx         # i = 0
.Lp1_i:
	cmpl    %ebx, %ecx
	jge     .Lp1_done

	# Compute pointers for row i
	# tmp_row = tmp + i * nj * 8
	movq    %r13, %rax         # nj
	imulq   %rcx, %rax
	shlq    $3, %rax
	movq    88(%rbp), %rdx     # tmp
	addq    %rax, %rdx         # rdx = &tmp[i][0]

	# A_row = A + i * nk * 8
	movq    %r14, %rax         # nk
	imulq   %rcx, %rax
	shlq    $3, %rax
	movq    80(%rbp), %rax     # A - wait, this overwrites rax
	# Let me redo:
	movq    80(%rbp), %rax     # A base
	movq    %r14, %rbp         # nk
	imulq   %rcx, %rbp
	shlq    $3, %rbp
	addq    %rax, %rbp         # rbp = &A[i][0]

	# Zero tmp row i
	movq    96(%rbp), %rax     # nj_aligned4
	shrl    $2, %rax
	movq    %rdx, %rdi         # rdi = tmp row pointer (temporarily)
.Lp1_zero_vec:
	test    %rax, %rax
	jz      .Lp1_zero_scalar
	vpxor   %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rdi)
	addq    $32, %rdi
	decq    %rax
	jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
	# Scalar tail for zeroing
	movq    %r13, %rax         # nj
	movq    96(%rbp), %rbp     # nj_aligned4
	subq    %rbp, %rax         # rax = nj - nj_aligned4
.Lp1_zero_scalar_loop:
	test    %rax, %rax
	jz      .Lp1_k_loop
	movq    $0, (%rdi)
	addq    $8, %rdi
	decq    %rax
	jmp     .Lp1_zero_scalar_loop
.Lp1_k_loop:
	# Reset rdi to start of tmp row
	movq    %r13, %rax         # nj
	imulq   %rcx, %rax
	shlq    $3, %rax
	movq    88(%rbp), %rax     # tmp - wait, rax is used
	# Let me recompute tmp row pointer
	movq    88(%rbp), %rdi     # tmp
	movq    %r13, %rax         # nj
	imulq   %rcx, %rax
	shlq    $3, %rax
	addq    %rax, %rdi         # rdi = &tmp[i][0]

	xorl    %esi, %esi         # k = 0
.Lp1_k:
	cmpl    %r14b, %esi        # r14 = nk, but it's 64-bit. Let me use r14d or compare with r14.
	# Actually r14 is 64-bit. Let me use a different comparison.
	cmpq    %r14, %rsi         # Wait, esi is 32-bit. Let me use rsi.
	# Let me redo: use rsi for k (64-bit)
	jge     .Lp1_next_i

	# s = alpha * A[i][k]
	# A[i][k] = rbp + k * 8
	leaq    (%rbp, %rsi, 8), %rax
	movsd   (%rax), %xmm0
	vmulsd  %ymm2, %xmm0, %xmm0  # xmm0 = alpha * A[i][k]
	vbroadcastsd %xmm0, %ymm0     # ymm0 = s

	# B row k: B + k * nj * 8
	movq    %r13, %rax         # nj
	imulq   %rsi, %rax
	shlq    $3, %rax
	addq    %r10, %rax         # rax = &B[k][0]
	movq    %rax, %rcx         # rcx = B row pointer

	# tmp[i][j] += s * B[k][j] for j = 0 to nj-1
	# Vector part: nj_aligned4 elements
	movq    96(%rbp), %rax     # nj_aligned4
	shrl    $2, %rax
	movq    %rax, %r8          # r8 = vector loop count

.Lp1_vec:
	test    %r8, %r8
	jz      .Lp1_scalar
	vmovupd (%rdi), %ymm4
	vmovupd (%rcx), %ymm5
	vmulps  %ymm0, %ymm5, %ymm5
	vaddps  %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%rdi)
	addq    $32, %rdi
	addq    $32, %rcx
	decq    %r8
	jmp     .Lp1_vec
.Lp1_scalar:
	# Scalar tail
	movq    %r13, %rax         # nj
	movq    96(%rbp), %rbp     # nj_aligned4 - wait, rbp is A row pointer!
	# I need to save A row pointer. Let me use a different register.
	# This is getting messy. Let me save A row pointer in r15 or on stack.

	# Let me restart with a cleaner register allocation.

.Lp1_next_i:
	# placeholder - will fix

.Lp1_done:
	# placeholder

.Lp2_done:
	vzeroupper
	leave
	ret
