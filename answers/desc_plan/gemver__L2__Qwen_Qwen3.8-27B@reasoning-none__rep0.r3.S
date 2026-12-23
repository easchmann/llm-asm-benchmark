.text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, 
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Calling convention:
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = A
#   %r8  = u1
#   %r9  = v1
#   Stack args:
#     [rbp+16] = u2
#     [rbp+24] = v2
#     [rbp+32] = w
#     [rbp+40] = x
#     [rbp+48] = y
#     [rbp+56] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp          # space for alpha and beta
    
    # Save alpha and beta
    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta
    
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    
    # Load arguments into registers
    movq    %rdi, %rdx         # n
    movq    %rcx, %rbx         # A
    movq    %r8,  %r12         # u1
    movq    %r9,  %r13         # v1
    movq    16(%rbp), %r14     # u2
    movq    24(%rbp), %r15     # v2
    movq    32(%rbp), %r10     # w
    movq    40(%rbp), %r11     # x
    movq    48(%rbp), %rcx     # y
    movq    56(%rbp), %rsi     # z
    
    # ============================================================
    # PHASE 1: A = A + u1 v1^T + u2 v2^T
    # For each row i:
    #   For each column j:
    #     A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorl    %r8d, %r8d         # i = 0

.p1_outer:
    cmpq    %rdx, %r8
    jge     .p1_done

    # Load u1[i] and u2[i]
    movsd   (%r12,%r8,8), %xmm0    # u1[i]
    movsd   (%r14,%r8,8), %xmm1    # u2[i]
    
    # Compute pointer to row i of A
    movq    %r8, %r9
    imulq   %rdx, %r9
    shlq    $3, %r9
    leaq    (%rbx,%r9), %r9        # &A[i*n]
    
    # Inner loop over columns j
    xorl    %eax, %eax             # j = 0

.p1_inner:
    cmpq    %rdx, %rax
    jge     .p1_inner_done

    # Load v1[j] and v2[j]
    movsd   (%r13,%rax,8), %xmm2   # v1[j]
    movsd   (%r15,%rax,8), %xmm3   # v2[j]
    
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm0, %xmm2           # u1[i] * v1[j]
    mulsd   %xmm1, %xmm3           # u2[i] * v2[j]
    addsd   %xmm3, %xmm2           # sum
    
    # A[i][j] += sum
    movsd   (%r9,%rax,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r9,%rax,8)
    
    addq    $1, %rax
    jmp     .p1_inner

.p1_inner_done:
    addq    $1, %r8
    jmp     .p1_outer

.p1_done:
    # ============================================================
    # PHASE 2: x = x + beta * A^T * y + z
    # t[i] = sum_j A[j][i] * y[j]  (column i of A dot y)
    # x[i] += beta * t[i] + z[i]
    # ============================================================
    movsd   8(%rsp), %xmm0         # beta
    
    xorl    %r8d, %r8d             # i = 0

.p2_outer:
    cmpq    %rdx, %r8
    jge     .p2_done

    # Compute t[i] = sum_j A[j*n + i] * y[j]
    xorpd   %xmm1, %xmm1           # accumulator = 0
    xorl    %r9d, %r9d             # j = 0

.p2_inner:
    cmpq    %rdx, %r9
    jge     .p2_inner_done

    # Compute &A[j*n + i]
    movq    %r9, %rax
    imulq   %rdx, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    
    movsd   (%rbx,%rax), %xmm2     # A[j*n + i]
    movsd   (%rcx,%r9,8), %xmm3    # y[j]
    mulsd   %xmm2, %xmm3           # A[j*n+i] * y[j]
    addsd   %xmm3, %xmm1           # accumulate
    
    addq    $1, %r9
    jmp     .p2_inner

.p2_inner_done:
    # x[i] += beta * t[i] + z[i]
    mulsd   %xmm1, %xmm0           # beta * t[i]
    movsd   (%r11,%r8,8), %xmm2    # x[i]
    addsd   %xmm0, %xmm2
    movsd   (%rsi,%r8,8), %xmm3    # z[i]
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r11,%r8,8)
    
    addq    $1, %r8
    jmp     .p2_outer

.p2_done:
    # ============================================================
    # PHASE 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    movsd   0(%rsp), %xmm0         # alpha
    
    xorl    %r8d, %r8d             # i = 0

.p3_outer:
    cmpq    %rdx, %r8
    jge     .p3_done

    # Compute dot product of row i of A with x
    xorpd   %xmm1, %xmm1           # accumulator = 0
    xorl    %r9d, %r9d             # j = 0
    
    # Pointer to row i of A
    movq    %r8, %rax
    imulq   %rdx, %rax
    shlq    $3, %rax
    leaq    (%rbx,%rax), %rax      # &A[i*n]

.p3_inner:
    cmpq    %rdx, %r9
    jge     .p3_inner_done

    movsd   (%rax,%r9,8), %xmm2    # A[i*n + j]
    movsd   (%r11,%r9,8), %xmm3    # x[j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1           # accumulate
    
    addq    $1, %r9
    jmp     .p3_inner

.p3_inner_done:
    # w[i] += alpha * sum
    movsd   0(%rsp), %xmm0         # alpha
    mulsd   %xmm1, %xmm0           # alpha * sum
    movsd   (%r10,%r8,8), %xmm2    # w[i]
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r10,%r8,8)
    
    addq    $1, %r8
    jmp     .p3_outer

.p3_done:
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
