    .text
    .globl gemver
    .type gemver, @function

# System V AMD64 calling convention:
# %rdi = n
# %rsi = alpha
# %rdx = beta
# %rcx = A
# %r8  = u1
# %r9  = v1
# [rsp+8]  = u2
# [rsp+16] = v2
# [rsp+24] = w
# [rsp+32] = x
# [rsp+40] = y
# [rsp+48] = z

# We need to preserve callee-saved registers we use:
# rbx, r12, r13, r14, r15
# We'll use:
# rax = n (and temp)
# rbx = loop counter i
# rdi = temp (j counter, offsets)
# rsi = alpha (save early!)
# rdx = beta (save early!)
# rcx = A
# r8  = u1
# r9  = v1
# r10 = u2
# r11 = v2
# r12 = w
# r13 = x
# r14 = y
# r15 = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta to stack before they get clobbered
    # Stack layout after the 5 pushes:
    # [rsp+40] = u2
    # [rsp+48] = v2
    # [rsp+56] = w
    # [rsp+64] = x
    # [rsp+72] = y
    # [rsp+80] = z
    # We'll save alpha and beta at [rsp-16] and [rsp-24]
    subq    $16, %rsp
    movq    %rsi, 0(%rsp)    # save alpha
    movq    %rdx, 8(%rsp)    # save beta

    # Load stack arguments
    movq    40(%rbp), %r10   # u2
    movq    48(%rbp), %r11   # v2
    movq    56(%rbp), %r12   # w
    movq    64(%rbp), %r13   # x
    movq    72(%rbp), %r14   # y
    movq    80(%rbp), %r15   # z

    # n in %rdi
    movq    %rdi, %rax       # rax = n

    # ============================================================
    # Step 1: A = A + u1 v1^T + u2 v2^T
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================

    movq    $0, %rbx          # i = 0

.Lrow_loop:
    cmpq    %rax, %rbx
    jge     .Lrow_loop_done

    # Pre-compute row pointer: A + i*n
    movq    %rax, %rdi
    imulq   %rbx, %rdi        # rdi = i * n
    leaq    (%rcx, %rdi, 8), %rdi  # rdi = &A[i*n]

    # Load u1[i] and u2[i]
    movsd   (%r8, %rbx, 8), %xmm0   # xmm0 = u1[i]
    movsd   (%r10, %rbx, 8), %xmm1  # xmm1 = u2[i]

    # Inner loop over j
    movq    $0, %rdi          # We'll use rax for j? No, rax is n.
    # Let's use a different approach. Use rbx for i, and we need j.
    # Let me use r8... no, r8 is u1.
    # Let me use rsi for j, but rsi has alpha. I saved it, so I can reload.
    # Actually, let me just use the fact that I have rax = n.
    # I'll use rdi as j, but I used rdi for row pointer. Let me restructure.

    # Let me use a register for j. I'll use rsi (reload alpha later from stack).
    movq    $0, %rsi          # j = 0

.Lcol_loop:
    cmpq    %rax, %rsi
    jge     .Lcol_loop_done

    # v1[j] at %r9 + 8*rsi
    # v2[j] at %r11 + 8*rsi
    # A[i*n + j] at %rdi + 8*rsi

    movsd   (%r9, %rsi, 8), %xmm2    # xmm2 = v1[j]
    movsd   (%r11, %rsi, 8), %xmm3   # xmm3 = v2[j]

    # Compute u1[i] * v1[j] + u2[i] * v2[j]
    # But xmm0 and xmm1 were u1[i] and u2[i], which get modified by mulsd.
    # I need to preserve u1[i] and u2[i]. Let me use different registers.

    # Let me reload u1[i] and u2[i] each iteration, or save them.
    # Since they're constant for the inner loop, let me save them to stack or use more registers.
    # Actually, I can just reload them from memory each iteration.

    # Let me restructure: save u1[i] and u2[i] to xmm4 and xmm5
    # Actually, let me just reload them each time from memory.

    # Hmm, this is inefficient. Let me use xmm4 for u1[i] and xmm5 for u2[i].
    # But I already loaded them into xmm0 and xmm1. Let me reload into xmm4 and xmm5.

    movsd   (%r8, %rbx, 8), %xmm4   # xmm4 = u1[i] (preserved)
    movsd   (%r10, %rbx, 8), %xmm5  # xmm5 = u2[i] (preserved)

    # Now compute:
    mulsd   %xmm2, %xmm4              # xmm4 = u1[i] * v1[j]
    mulsd   %xmm3, %xmm5              # xmm5 = u2[i] * v2[j]
    addsd   %xmm5, %xmm4              # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]

    # A[i*n + j] += xmm4
    # The row pointer was in rdi, but I overwrote it. Let me recompute.
    # Actually, I computed rdi = &A[i*n] before the inner loop, but then I used rsi for j.
    # The row pointer should still be valid if I didn't modify rdi. Let me check.
    # I set rdi = &A[i*n] before the inner loop. Then I set rsi = 0 for j.
    # So rdi should still be the row start.

    movsd   (%rdi, %rsi, 8), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rdi, %rsi, 8)

    incq    %rsi
    jmp     .Lcol_loop

.Lcol_loop_done:
    incq    %rbx
    jmp     .Lrow_loop

.Lrow_loop_done:

    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # (A^T * y)[i] = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    # x[i] += beta * (A^T * y)[i] + z[i]
    # ============================================================

    # Load beta
    movq    8(%rsp), %rdx      # beta

    movq    $0, %rbx          # i = 0

.Lstep2_outer:
    cmpq    %rax, %rbx
    jge     .Lstep2_outer_done

    # Compute (A^T * y)[rbx] = sum_{j=0}^{n-1} A[j*n + rbx] * y[j]
    xorps   %xmm0, %xmm0      # xmm0 = 0.0 (temp)

    movq    $0, %rsi          # j = 0

.Lstep2_inner:
    cmpq    %rax, %rsi
    jge     .Lstep2_inner_done

    # A[j*n + i] where j=%rsi, i=%rbx
    # Address = A + 8*(rsi * n + rbx)
    movq    %rsi, %rdi
    imulq   %rax, %rdi        # rdi = j * n
    addq    %rbx, %rdi        # rdi = j*n + i
    leaq    (%rcx, %rdi, 8), %rdi  # rdi = &A[j*n + i]

    # y[j] at %r14 + 8*rsi
    movsd   (%r14, %rsi, 8), %xmm1   # xmm1 = y[j]
    movsd   (%rdi), %xmm2             # xmm2 = A[j*n + i]

    mulsd   %xmm1, %xmm2              # xmm2 = A[j*n+i] * y[j]
    addsd   %xmm2, %xmm0              # xmm0 += A[j*n+i] * y[j]

    incq    %rsi
    jmp     .Lstep2_inner

.Lstep2_inner_done:
    # xmm0 = (A^T * y)[i]
    # x[i] += beta * xmm0 + z[i]

    # Load z[i]
    movsd   (%r15, %rbx, 8), %xmm1   # xmm1 = z[i]

    # Compute beta * xmm0 + xmm1
    movq    %rdx, %xmm3              # xmm3 = beta
    mulsd   %xmm3, %xmm0             # xmm0 = beta * (A^T*y)[i]
    addsd   %xmm1, %xmm0             # xmm0 = beta*(A^T*y)[i] + z[i]

    # x[i] += xmm0
    movsd   (%r13, %rbx, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13, %rbx, 8)

    incq    %rbx
    jmp     .Lstep2_outer

.Lstep2_outer_done:

    # ============================================================
    # Step 3: w = w + alpha * A * x
    # (A * x)[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # w[i] += alpha * (A * x)[i]
    # ============================================================

    # Load alpha
    movq    0(%rsp), %rsi      # alpha

    movq    $0, %rbx          # i = 0

.Lstep3_outer:
    cmpq    %rax, %rbx
    jge     .Lstep3_outer_done

    # Compute (A * x)[rbx] = sum_{j=0}^{n-1} A[rbx*n + j] * x[j]
    xorps   %xmm0, %xmm0      # xmm0 = 0.0 (temp)

    # Row pointer for A: A + rbx*n
    movq    %rbx, %rdi
    imulq   %rax, %rdi        # rdi = i * n
    leaq    (%rcx, %rdi, 8), %rdi  # rdi = &A[i*n]

    movq    $0, %rsi          # j = 0

.Lstep3_inner:
    cmpq    %rax, %rsi
    jge     .Lstep3_inner_done

    # A[i*n + j] at %rdi + 8*rsi
    # x[j] at %r13 + 8*rsi

    movsd   (%rdi, %rsi, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd   (%r13, %rsi, 8), %xmm2   # xmm2 = x[j]

    mulsd   %xmm2, %xmm1              # xmm1 = A[i*n+j] * x[j]
    addsd   %xmm1, %xmm0              # xmm0 += A[i*n+j] * x[j]

    incq    %rsi
    jmp     .Lstep3_inner

.Lstep3_inner_done:
    # xmm0 = (A*x)[i]
    # w[i] += alpha * xmm0

    # alpha is in %rsi
    movq    %rsi, %xmm3           # xmm3 = alpha
    mulsd   %xmm3, %xmm0          # xmm0 = alpha * (A*x)[i]

    # w[i] += xmm0
    movsd   (%r12, %rbx, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r12, %rbx, 8)

    incq    %rbx
    jmp     .Lstep3_outer

.Lstep3_outer_done:

    # Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
