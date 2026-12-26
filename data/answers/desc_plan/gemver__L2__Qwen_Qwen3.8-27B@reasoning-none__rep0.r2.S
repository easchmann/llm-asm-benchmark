# gemver - x86-64 implementation
# System V AMD64 ABI
# Arguments:
#   %rdi = n (long)
#   %xmm0 = alpha (double)
#   %xmm1 = beta (double)
#   %rcx = A (double*)
#   %r8  = u1 (const double*)
#   %r9  = v1 (const double*)
#   Stack args (after push %rbp):
#     [rbp+16] = u2 (const double*)
#     [rbp+24] = v2 (const double*)
#     [rbp+32] = w (double*)
#     [rbp+40] = x (double*)
#     [rbp+48] = y (const double*)
#     [rbp+56] = z (const double*)

.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp        # 16-byte alignment for local vars (alpha, beta)

    # Save alpha and beta to stack (local variables)
    movsd   %xmm0, 0(%rsp)      # alpha at [rsp+0]
    movsd   %xmm1, 8(%rsp)     # beta at [rsp+8]

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Assign arguments to registers
    movq    %rcx, %rbx       # rbx = A
    movq    %r8,  %r12       # r12 = u1
    movq    %r9,  %r13       # r13 = v1
    movq    16(%rbp), %r14   # r14 = u2
    movq    24(%rbp), %r15   # r15 = v2
    movq    32(%rbp), %r10   # r10 = w
    movq    40(%rbp), %r11   # r11 = x
    movq    48(%rbp), %rcx   # rcx = y
    movq    56(%rbp), %rsi   # rsi = z
    movq    %rdi, %rdx       # rdx = n

    # ====================================================================
    # PHASE 1: A = A + u1 v1^T + u2 v2^T
    # For i = 0 to n-1:
    #   u1_i = u1[i], u2_i = u2[i]
    #   For j = 0 to n-1:
    #     A[i*n + j] += u1_i * v1[j] + u2_i * v2[j]
    # ====================================================================
    xorl    %r8d, %r8d       # i = 0

.phase1_row_loop:
    cmpq    %rdx, %r8
    jge     .phase1_done

    # Load u1[i] and u2[i]
    movsd   (%r12,%r8,8), %xmm0   # u1[i]
    movsd   (%r14,%r8,8), %xmm1   # u2[i]

    # Compute row start: &A[i*n]
    movq    %r8, %r9
    imulq   %rdx, %r9
    shlq    $3, %r9
    leaq    (%rbx,%r9), %r9       # r9 = &A[i*n]

    # Inner loop: j = 0 to n-1
    xorl    %eax, %eax              # j = 0

.phase1_inner_loop:
    cmpq    %rdx, %rax
    jge     .phase1_inner_done

    # Load v1[j], v2[j]
    movsd   (%r13,%rax,8), %xmm2   # v1[j]
    movsd   (%r15,%rax,8), %xmm3   # v2[j]

    # Compute u1_i * v1[j] + u2_i * v2[j]
    mulsd   %xmm0, %xmm2           # u1[i] * v1[j]
    mulsd   %xmm1, %xmm3           # u2[i] * v2[j]
    addsd   %xmm3, %xmm2           # sum

    # A[i*n + j] += sum
    movsd   (%r9,%rax,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r9,%rax,8)

    addq    $1, %rax
    jmp     .phase1_inner_loop

.phase1_inner_done:
    addq    $1, %r8
    jmp     .phase1_row_loop

.phase1_done:
    # ====================================================================
    # PHASE 2: x = x + beta * A^T y + z
    # t[i] = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    # x[i] = x[i] + beta * t[i] + z[i]
    # ====================================================================
    movsd   8(%rsp), %xmm0         # load beta

    xorl    %r8d, %r8d             # i = 0

.phase2_loop:
    cmpq    %rdx, %r8
    jge     .phase2_done

    # Compute t = dot product of column i of A with y
    xorpd   %xmm1, %xmm1           # t = 0
    xorl    %r9d, %r9d             # j = 0

.phase2_inner_loop:
    cmpq    %rdx, %r9
    jge     .phase2_inner_done

    # A[j*n + i]
    movq    %r9, %rax
    imulq   %rdx, %rax
    addq    %r8, %rax
    shlq    $3, %rax

    movsd   (%rbx,%rax), %xmm2     # A[j*n + i]
    movsd   (%rcx,%r9,8), %xmm3    # y[j]
    mulsd   %xmm2, %xmm3           # A[j*n+i] * y[j]
    addsd   %xmm3, %xmm1           # accumulate

    addq    $1, %r9
    jmp     .phase2_inner_loop

.phase2_inner_done:
    # x[i] += beta * t + z[i]
    movsd   8(%rsp), %xmm0         # beta
    mulsd   %xmm1, %xmm0           # beta * t
    movsd   (%r11,%r8,8), %xmm2    # x[i]
    addsd   %xmm0, %xmm2
    movsd   (%rsi,%r8,8), %xmm3    # z[i]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r11,%r8,8)    # store x[i]

    addq    $1, %r8
    jmp     .phase2_loop

.phase2_done:
    # ====================================================================
    # PHASE 3: w = w + alpha * A x
    # w[i] += alpha * sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # ====================================================================
    movsd   0(%rsp), %xmm0         # load alpha

    xorl    %r8d, %r8d             # i = 0

.phase3_loop:
    cmpq    %rdx, %r8
    jge     .phase3_done

    # Compute dot product of row i of A with x
    xorpd   %xmm1, %xmm1           # sum = 0
    xorl    %r9d, %r9d             # j = 0

    # Row start: &A[i*n]
    movq    %r8, %rax
    imulq   %rdx, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %rax      # rax = &A[i*n]

.phase3_inner_loop:
    cmpq    %rdx, %r9
    jge     .phase3_inner_done

    movsd   (%rax,%r9,8), %xmm2    # A[i*n + j]
    movsd   (%r11,%r9,8), %xmm3    # x[j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1           # accumulate

    addq    $1, %r9
    jmp     .phase3_inner_loop

.phase3_inner_done:
    # w[i] += alpha * sum
    movsd   0(%rsp), %xmm0         # alpha
    mulsd   %xmm1, %xmm0           # alpha * sum
    movsd   (%r10,%r8,8), %xmm2    # w[i]
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r10,%r8,8)    # store w[i]

    addq    $1, %r8
    jmp     .phase3_loop

.phase3_done:
    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    leaveq
    retq

.size gemver, .-gemver
