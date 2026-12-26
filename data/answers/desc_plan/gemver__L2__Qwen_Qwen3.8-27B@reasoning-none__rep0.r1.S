# gemver - x86-64 implementation
# System V AMD64 ABI
# Arguments:
#   %rdi = n (long)
#   %xmm0 = alpha (double)
#   %xmm1 = beta (double)
#   %rcx = A (double*)
#   %r8  = u1 (const double*)
#   %r9  = v1 (const double*)
#   [rsp+8+8] = u2 (const double*)  -- after push rbp
#   [rsp+8+16] = v2
#   [rsp+8+24] = w
#   [rsp+8+32] = x
#   [rsp+8+40] = y
#   [rsp+8+48] = z

.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp        # align stack to 16 bytes, room for temps

    # Save alpha and beta
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # Load arguments into registers
    # %rbx = A
    movq    %rcx, %rbx
    # %r12 = u1
    movq    %r8, %r12
    # %r13 = v1
    movq    %r9, %r13
    # %r14 = u2 (stack arg 7)
    movq    16(%rbp), %r14
    # %r15 = v2 (stack arg 8)
    movq    24(%rbp), %r15
    # %r10 = w (stack arg 9)
    movq    32(%rbp), %r10
    # %r11 = x (stack arg 10)
    movq    40(%rbp), %r11
    # %r16... wait, r16 not available. Let's use %rax, %rdx, %rcx, %rsi for y, z, etc.
    # Actually, we have:
    # %rax, %rdx, %rcx, %rsi, %rdi are caller-saved and can be used.
    # But we need n. Let's store n in %r14? No, r14 is u2.
    # Let's use:
    # %rbx = A
    # %r12 = u1
    # %r13 = v1
    # %r14 = u2
    # %r15 = v2
    # %rax = w
    # %rdx = x
    # %rcx = y
    # %rsi = z
    # %r10 = n  (re-purpose one of the callee-saved? No, let's save r10-r15 differently)

    # Let me re-plan registers more carefully:
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # We need to save: rbx, rbp, r12, r13, r14, r15
    # Let's save them properly.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Now assign:
    movq    %rcx, %rbx       # rbx = A
    movq    %r8,  %r12       # r12 = u1
    movq    %r9,  %r13       # r13 = v1
    movq    16(%rbp), %r14   # r14 = u2
    movq    24(%rbp), %r15   # r15 = v2
    movq    32(%rbp), %rax   # rax = w
    movq    40(%rbp), %rdx   # rdx = x
    movq    48(%rbp), %rcx   # rcx = y
    movq    56(%rbp), %rsi   # rsi = z
    movq    %rdi, %r8        # r8 = n (reuse r8 since u1 is now in r12)

    # ====================================================================
    # PHASE 1: A = A + u1 v1^T + u2 v2^T
    # For i = 0 to n-1:
    #   u1_i = u1[i], u2_i = u2[i]
    #   For j = 0 to n-1:
    #     A[i*n + j] += u1_i * v1[j] + u2_i * v2[j]
    # ====================================================================
    xorl    %r9d, %r9d       # i = 0

    phase1_row_loop:
    cmpq    %r8, %r9
    jge     phase1_done

    # Load u1[i] and u2[i]
    movsd   (%r12,%r9,8), %xmm0   # u1[i]
    movsd   (%r14,%r9,8), %xmm1   # u2[i]

    # Compute row start: &A[i*n]
    movq    %r9, %r10
    imulq   %r8, %r10
    shlq    $3, %r10
    leaq    (%rbx,%r10), %r10     # r10 = &A[i*n]

    # Inner loop: j = 0 to n-1
    xorl    %r11d, %r11d           # j = 0

    phase1_inner_loop:
    cmpq    %r8, %r11
    jge     phase1_inner_done

    # Load v1[j], v2[j]
    movsd   (%r13,%r11,8), %xmm2   # v1[j]
    movsd   (%r15,%r11,8), %xmm3   # v2[j]

    # Compute u1_i * v1[j] + u2_i * v2[j]
    mulsd   %xmm0, %xmm2           # u1[i] * v1[j]
    mulsd   %xmm1, %xmm3           # u2[i] * v2[j]
    addsd   %xmm3, %xmm2           # sum

    # A[i*n + j] += sum
    movsd   (%r10,%r11,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r10,%r11,8)

    addq    $1, %r11
    jmp     phase1_inner_loop

    phase1_inner_done:
    addq    $1, %r9
    jmp     phase1_row_loop

    phase1_done:
    # ====================================================================
    # PHASE 2: x = x + beta * A^T y + z
    # t[i] = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    # x[i] = x[i] + beta * t[i] + z[i]
    # ====================================================================
    movsd   8(%rbp-8), %xmm0       # beta (from stack)

    xorl    %r9d, %r9d             # i = 0

    phase2_loop:
    cmpq    %r8, %r9
    jge     phase2_done

    # Compute t = dot product of column i of A with y
    xorpd   %xmm1, %xmm1           # t = 0
    xorl    %r10d, %r10d           # j = 0

    phase2_inner_loop:
    cmpq    %r8, %r10
    jge     phase2_inner_done

    # A[j*n + i]
    movq    %r10, %r11
    imulq   %r8, %r11
    addq    %r9, %r11
    shlq    $3, %r11

    movsd   (%rbx,%r11), %xmm2     # A[j*n + i]
    movsd   (%rcx,%r10,8), %xmm3   # y[j]
    mulsd   %xmm2, %xmm3           # A[j*n+i] * y[j]
    addsd   %xmm3, %xmm1           # accumulate

    addq    $1, %r10
    jmp     phase2_inner_loop

    phase2_inner_done:
    # x[i] += beta * t + z[i]
    movsd   8(%rbp-8), %xmm0       # beta
    mulsd   %xmm1, %xmm0           # beta * t
    movsd   (%rdx,%r9,8), %xmm2    # x[i]
    addsd   %xmm0, %xmm2
    movsd   (%rsi,%r9,8), %xmm3    # z[i]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%rdx,%r9,8)    # store x[i]

    addq    $1, %r9
    jmp     phase2_loop

    phase2_done:
    # ====================================================================
    # PHASE 3: w = w + alpha * A x
    # w[i] += alpha * sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # ====================================================================
    movsd   0(%rbp-8), %xmm0       # alpha

    xorl    %r9d, %r9d             # i = 0

    phase3_loop:
    cmpq    %r8, %r9
    jge     phase3_done

    # Compute dot product of row i of A with x
    xorpd   %xmm1, %xmm1           # sum = 0
    xorl    %r10d, %r10d           # j = 0

    # Row start: &A[i*n]
    movq    %r9, %r11
    imulq   %r8, %r11
    shlq    $3, %r11
    leaq    (%rbx,%r11), %r11      # r11 = &A[i*n]

    phase3_inner_loop:
    cmpq    %r8, %r10
    jge     phase3_inner_done

    movsd   (%r11,%r10,8), %xmm2   # A[i*n + j]
    movsd   (%rdx,%r10,8), %xmm3   # x[j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1           # accumulate

    addq    $1, %r10
    jmp     phase3_inner_loop

    phase3_inner_done:
    # w[i] += alpha * sum
    movsd   0(%rbp-8), %xmm0       # alpha
    mulsd   %xmm1, %xmm0           # alpha * sum
    movsd   (%rax,%r9,8), %xmm2    # w[i]
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rax,%r9,8)    # store w[i]

    addq    $1, %r9
    jmp     phase3_loop

    phase3_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    retq

.size gemver, .-gemver
