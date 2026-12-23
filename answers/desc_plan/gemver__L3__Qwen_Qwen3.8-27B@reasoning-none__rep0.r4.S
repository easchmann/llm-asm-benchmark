	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)
#
# System V AMD64 ABI:
#   %rdi  = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx  = A
#   %r8   = u1
#   %r9   = v1
#   %r10  = u2
#   %r11  = v2
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

gemver:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10
	pushq   %r9
	pushq   %r8
	pushq   %rcx

	subq    $32, %rsp

	# Save n and pointers
	movq    %rdi, %r14            # r14 = n
	movq    %rcx, %r15            # r15 = A

	# Load w, x, y, z from stack
	# After 11 pushes (88 bytes), the original stack arguments are at rsp+88+8=96, etc.
	# w is at rsp+96
	# x is at rsp+104
	# y is at rsp+112
	# z is at rsp+120
	# But we also did subq $32, %rsp.
	# So rsp is now 120 bytes lower than the function entry rsp.
	# Entry rsp + 8 = w
	# Current rsp = Entry rsp - 120
	# So w is at Current rsp + 128?
	# Let's trace:
	# Entry: rsp = R
	# push rbx: rsp = R-8
	# ...
	# push rcx: rsp = R-88
	# subq $32: rsp = R-120
	# Arg w was at R+8.
	# Relative to current rsp (R-120), w is at R-120 + 128 = R+8. Correct.
	# Arg x was at R+16 -> R-120 + 136 = R+16.
	# Arg y was at R+24 -> R-120 + 144 = R+24.
	# Arg z was at R+32 -> R-120 + 152 = R+32.

	movq    128(%rsp), %rbp       # rbp = w
	movq    136(%rsp), %rbx       # rbx = x
	movq    144(%rsp), %r12       # r12 = y
	movq    152(%rsp), %r13       # r13 = z

	# Save u1, v1, u2, v2 base pointers
	# They are in r8, r9, r10, r11 which were pushed.
	# r8 (u1) is at rsp + 8 (first push was rbx... wait, order matters)
	# Push order: rbx, rbp, r12, r13, r14, r15, r11, r10, r9, r8, rcx
	# So:
	# rsp+0: rcx (A)
	# rsp+8: r8 (u1)
	# rsp+16: r9 (v1)
	# rsp+24: r10 (u2)
	# rsp+32: r11 (v2)
	# We don't need to move them to callee saved if we just use them directly?
	# But we need their base addresses.
	# Let's load them into callee saved registers we haven't fully allocated or just use them.
	# We have r12=y, r13=z, r14=n, r15=A, rbx=x, rbp=w.
	# We are out of 64-bit callee saved regs for u1, v1, u2, v2.
	# We can keep them in the stack slots or use general regs carefully.
	# Let's just load them into general regs each time or store in local stack vars.
	# Local stack vars:
	# rsp+0..31 is available.
	movq    8(%rsp), %r11         # r11 = u1 base
	movq    16(%rsp), %r10        # r10 = v1 base
	movq    24(%rsp), %r9         # r9 = u2 base
	movq    32(%rsp), %r8         # r8 = v2 base
	# Wait, r8, r9, r10, r11 are caller saved, but we can use them as temps if we restore later?
	# No, we just restored them from stack. We can use them freely now as they hold the pointers we need.
	# But we need to be careful not to clobber them if we need the base address later.
	# For Phase 1, we need u1[i], u2[i] in outer loop. So we need the base.
	# Let's assign:
	# %r11 -> u1_base
	# %r10 -> v1_base
	# %r9 -> u2_base
	# %r8 -> v2_base
	# This uses 4 more regs. Total used: r8, r9, r10, r11, rbx, rbp, r12, r13, r14, r15.
	# We have rax, rcx, rdx, rsi, rdi, r10, r11... wait r10, r11 are in use.
	# rax, rcx, rdx, rsi, rdi are available.
	# That's 5 general regs for indexing. Should be enough.

	# Keep alpha and beta in xmm registers
	# alpha was in xmm0, beta in xmm1.
	# We need to save them because we might clobber xmm0/1.
	# Let's move them to xmm14, xmm15? But xmm14/15 are callee saved?
	# SSE2 ABI: xmm0-xmm7 are caller saved. xmm8-xmm15 are caller saved too in Linux?
	# Actually, only xmm0-xmm7 are part of the return value/caller saved in some contexts, but for arguments:
	# System V AMD64: xmm0-xmm7 are caller saved.
	# So we must save alpha and beta if we use other xmm regs.
	# We will use xmm14 and xmm15? No, they are caller saved too.
	# We need to push them or use stack.
	# Let's push them on the local stack.
	pushq   %rdx    # dummy to align? No, just use local stack.
	# We have 32 bytes of local stack.
	# Let's use the 32 bytes for:
	# [rsp+0]: alpha (8 bytes)
	# [rsp+8]: beta (8 bytes)
	# [rsp+16]: temp1
	# [rsp+24]: temp2
	movsd   %xmm0, 0(%rsp)        # save alpha
	movsd   %xmm1, 8(%rsp)        # save beta

	# ---------------------------------------------------------
	# Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ---------------------------------------------------------
	movq    $0, %rax              # i
.Lp1_i_loop:
	cmpq    %r14, %rax
	jge     .Lp1_done

	# Load u1[i], u2[i]
	# u1 base in r11, u2 base in r9
	leaq    (%r11, %rax, 8), %rsi # rsi -> u1[i]
	leaq    (%r9, %rax, 8), %rdx  # rdx -> u2[i]

	movsd   (%rsi), %xmm2         # xmm2 = u1[i]
	movsd   (%rdx), %xmm3         # xmm3 = u2[i]

	vbroadcastsd %xmm2, %ymm6    # ymm6 = u1[i]
	vbroadcastsd %xmm3, %ymm7    # ymm7 = u2[i]

	# Row pointer for A: A + i * n * 8
	imulq   %r14, %rax, %rax     # rax = i * n
	leaq    (%r15, %rax, 8), %rcx # rcx -> A[i]

	# Inner loop j
	movq    $0, %rbp              # j
.Lp1_j_loop:
	cmpq    %r14, %rbp
	jge     .Lp1_next_i

	# Vectorized inner loop (4 doubles)
	movq    %r14, %r8             # remaining
	subq    %rbp, %r8             # remaining = n - j
	cmpq    $4, %r8
	jb      .Lp1_tail

.Lp1_vec_loop:
	cmpq    $4, %r8
	jb      .Lp1_tail

	# Pointers
	leaq    (%r10, %rbp, 8), %rdx # rdx -> v1[j]
	leaq    (%r8, %rbp, 8), %rsi  # rsi -> v2[j]  -- Wait, r8 is remaining. Use original base.
	# Correction: v2 base is in %r8? No, we reused r8.
	# Let's stick to the assignment:
	# r11=u1, r10=v1, r9=u2, r8=v2.
	# But I used r8 for "remaining" above. That's a conflict.
	# Let's use %rax for remaining? No, rax is i.
	# Let's use %rdi for remaining.
	# Redo register allocation for inner loop:
	# r14 = n
	# r15 = A
	# r11 = u1_base
	# r10 = v1_base
	# r9 = u2_base
	# r8 = v2_base
	# rbp = j
	# rsi = temp ptr
	# rdx = temp ptr
	# rdi = remaining count
	# rcx = A row ptr

.Lp1_vec_loop_fixed:
	movq    %r14, %rdi            # remaining
	subq    %rbp, %rdi            # remaining = n - j
	cmpq    $4, %rdi
	jb      .Lp1_tail

	leaq    (%r10, %rbp, 8), %rdx # rdx -> v1[j]
	leaq    (%r8, %rbp, 8), %rsi  # rsi -> v2[j]
	leaq    (%rcx, %rbp, 8), %rax # rax -> A[i][j]

	vmovupd (%rdx), %ymm0         # ymm0 = v1[j..j+3]
	vmovupd (%rsi), %ymm1         # ymm1 = v2[j..j+3]

	vmulpd  %ymm6, %ymm0, %ymm2   # ymm2 = u1 * v1
	vmulpd  %ymm7, %ymm1, %ymm3   # ymm3 = u2 * v2
	vaddpd  %ymm2, %ymm3, %ymm4   # ymm4 = sum

	vaddpd  (%rax), %ymm4, %ymm5  # ymm5 = A + sum
	vmovupd %ymm5, (%rax)

	addq    $4, %rbp
	subq    $4, %rdi
	jmp     .Lp1_vec_loop_fixed

.Lp1_tail:
	# Scalar tail
	leaq    (%r10, %rbp, 8), %rdx # rdx -> v1[j]
	leaq    (%r8, %rbp, 8), %rsi  # rsi -> v2[j]
	leaq    (%rcx, %rbp, 8), %rax # rax -> A[i][j]

	movsd   (%rdx), %xmm0         # xmm0 = v1[j]
	mulsd   %xmm2, %xmm0          # xmm0 = u1 * v1
	movsd   (%rsi), %xmm1         # xmm1 = v2[j]
	mulsd   %xmm3, %xmm1          # xmm1 = u2 * v2
	addsd   %xmm0, %xmm1          # xmm1 = sum
	addsd   (%rax), %xmm1         # xmm1 = A + sum
	movsd   %xmm1, (%rax)

.Lp1_next_i:
	incq    %rax
	jmp     .Lp1_i_loop

.Lp1_done:
	# ---------------------------------------------------------
	# Phase 2: x = x + beta * A^T * y + z
	# ---------------------------------------------------------
	movq    $0, %rax              # k block index
.Lp2_k_loop:
	cmpq    %r14, %rax
	jge     .Lp2_done

	movq    %r14, %rcx
	subq    %rax, %rcx
	cmpq    $4, %rcx
	jb      .Lp2_tail

	# Vectorized k block
	vxorps  %ymm0, %ymm0, %ymm0   # ymm0 = acc
	movq    $0, %rdi              # i

.Lp2_i_loop:
	cmpq    %r14, %rdi
	jge     .Lp2_update_x

	# Calc offset i*n + k
	imulq   %r14, %rdi, %rsi     # rsi = i * n
	addq    %rax, %rsi            # rsi = i * n + k
	leaq    (%r15, %rsi, 8), %rdx # rdx -> A[i][k]
	vmovupd (%rdx), %ymm1         # ymm1 = A[i][k..k+3]

	# y[i]
	leaq    (%r12, %rdi, 8), %rsi # rsi -> y[i]
	movsd   (%rsi), %xmm2
	vbroadcastsd %xmm2, %ymm3

	vfmulpd %ymm1, %ymm3, %ymm4
	vaddpd  %ymm0, %ymm4, %ymm0   # acc += A[i][k] * y[i]

	incq    %rdi
	jmp     .Lp2_i_loop

.Lp2_update_x:
	# x[k..k+3] = x[k..k+3] + beta * acc + z[k..k+3]
	leaq    (%rbx, %rax, 8), %rdx # x base
	vmovupd (%rdx), %ymm1         # ymm1 = x[k..k+3]

	leaq    (%r13, %rax, 8), %rsi # z base
	vmovupd (%rsi), %ymm2         # ymm2 = z[k..k+3]

	# Load beta
	movsd   8(%rsp), %xmm3
	vbroadcastsd %xmm3, %ymm4

	vmulpd  %ymm0, %ymm4, %ymm5   # ymm5 = beta * acc
	vaddpd  %ymm1, %ymm5, %ymm6   # ymm6 = x + beta*acc
	vaddpd  %ymm2, %ymm6, %ymm7   # ymm7 = result
	vmovupd %ymm7, (%rdx)         # store to x

	addq    $4, %rax
	cmpq    %r14, %rax
	jb      .Lp2_k_loop

	jmp     .Lp2_done

.Lp2_tail:
	# Scalar tail for Phase 2
	# Process remaining k elements one by one
	movq    %rax, %rdi            # rdi = k
.Lp2_st_j_loop:
	cmpq    %r14, %rdi
	jge     .Lp2_done

	vxorps  %xmm0, %xmm0, %xmm0   # acc = 0
	movq    $0, %r8               # i
.Lp2_st_i_loop:
	cmpq    %r14, %r8
	jge     .Lp2_st_update

	# offset = i * n + k
	imulq   %r14, %r8, %rsi      # rsi = i * n
	addq    %rdi, %rsi            # rsi = i * n + k
	leaq    (%r15, %rsi, 8), %rdx # A[i][k]
	movsd   (%rdx), %xmm1

	# y[i]
	leaq    (%r12, %r8, 8), %rdx  # rdx -> y[i]
	movsd   (%rdx), %xmm2
	mulsd   %xmm1, %xmm2          # xmm2 = A[i][k] * y[i]
	addsd   %xmm2, %xmm0          # acc += ...

	incq    %r8
	jmp     .Lp2_st_i_loop

.Lp2_st_update:
	# x[k] = x[k] + beta * acc + z[k]
	leaq    (%rbx, %rdi, 8), %rdx # x[k]
	movsd   (%rdx), %xmm1
	leaq    (%r13, %rdi, 8), %rsi # z[k]
	movsd   (%rsi), %xmm2

	movsd   8(%rsp), %xmm3        # beta
	mulsd   %xmm0, %xmm3          # beta * acc
	addsd   %xmm3, %xmm1          # x + beta*acc
	addsd   %xmm2, %xmm1          # + z
	movsd   %xmm1, (%rdx)

	incq    %rdi
	jmp     .Lp2_st_j_loop

.Lp2_done:
	# ---------------------------------------------------------
	# Phase 3: w = w + alpha * A * x
	# ---------------------------------------------------------
	movq    $0, %rax
.Lp3_i_loop:
	cmpq    %r14, %rax
	jge     .Lp3_done

	vxorps  %ymm0, %ymm0, %ymm0   # acc = 0
	movq    $0, %rdi              # j

.Lp3_j_loop:
	cmpq    %r14, %rdi
	jge     .Lp3_update_w

	movq    %r14, %rcx
	subq    %rdi, %rcx
	cmpq    $4, %rcx
	jb      .Lp3_tail

.Lp3_vec_loop:
	cmpq    $4, %rcx
	jb      .Lp3_tail

	# A[i][j..j+3]
	imulq   %r14, %rax, %rsi     # i * n
	addq    %rdi, %rsi            # i * n + j
	leaq    (%r15, %rsi, 8), %rdx # A[i][j]
	vmovupd (%rdx), %ymm1

	# x[j..j+3]
	leaq    (%rbx, %rdi, 8), %rsi # x[j]
	vmovupd (%rsi), %ymm2

	vfmadd231pd %ymm1, %ymm2, %ymm0

	addq    $4, %rdi
	subq    $4, %rcx
	jmp     .Lp3_vec_loop

.Lp3_tail:
	# Scalar tail
	imulq   %r14, %rax, %rsi     # i * n
	addq    %rdi, %rsi            # i * n + j
	leaq    (%r15, %rsi, 8), %rdx # A[i][j]
	movsd   (%rdx), %xmm1

	leaq    (%rbx, %rdi, 8), %rsi # x[j]
	movsd   (%rsi), %xmm2
	vfmadd231pd %xmm1, %xmm2, %xmm0

	incq    %rdi
	jmp     .Lp3_j_loop

.Lp3_update_w:
	# sum = sum(ymm0)
	vextractf128 $1, %ymm0, %xmm1
	addsd   %xmm0, %xmm1          # sum = low + high

	# Load alpha
	movsd   0(%rsp), %xmm2        # alpha
	mulsd   %xmm1, %xmm2          # sum * alpha

	leaq    (%rbp, %rax, 8), %rdx # w[i]
	addsd   (%rdx), %xmm2
	movsd   %xmm2, (%rdx)

	incq    %rax
	jmp     .Lp3_i_loop

.Lp3_done:
	# Epilogue
	addq    $32, %rsp
	popq    %rcx
	popq    %r8
	popq    %r9
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack, "", @progbits
