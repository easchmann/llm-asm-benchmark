    .text
    .globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp          # align stack

    mov    %rdi, %rbp        # n
    mov    %rsi, %r12        # x1
    mov    %rdx, %r13        # x2
    mov    %rcx, %r14        # y_1
    mov    %r8,  %r15        # y_2
    mov    %r9,  %rbx        # A

    test   %rbp, %rbp
    jle    .Ldone

    # ---- x1 row loop ----
    xor    %r10d, %r10d      # i = 0
.Lrow_i:
    vxorpd %xmm0, %xmm0, %xmm0   # accumulator (use xmm0 for sum)
    xor    %r11d, %r11d      # j = 0
    # compute row pointer = A + i*n
    mov    %r10, %rax
    imul   %rbp, %rax
    lea    (%rbx, %rax, 8), %rdx   # rdx = &A[i][0]
.Lrow_j:
    movsd  (%r14, %r11, 8), %xmm1   # y_1[j]
    mulsd  (%rdx, %r11, 8), %xmm1   # A[i][j] * y_1[j]
    addsd  %xmm1, %xmm0
    inc    %r11
    cmp    %rbp, %r11
    jl     .Lrow_j
    # add to x1[i]
    addsd  (%r12, %r10, 8), %xmm0
    movsd  %xmm0, (%r12, %r10, 8)
    inc    %r10
    cmp    %rbp, %r10
    jl     .Lrow_i

    # ---- x2 column loop ----
    xor    %r10d, %r10d      # i = 0
.Lcol_i:
    vxorpd %xmm0, %xmm0, %xmm0
    xor    %r11d, %r11d      # j = 0
.Lcol_j:
    # A[j][i] = A[j*n + i]
    mov    %r11, %rax
    imul   %rbp, %rax
    add    %r10, %rax
    movsd  (%r15, %r11, 8), %xmm1   # y_2[j]
    mulsd  (%rbx, %rax, 8), %xmm1   # A[j][i] * y_2[j]
    addsd  %xmm1, %xmm0
    inc    %r11
    cmp    %rbp, %r11
    jl     .Lcol_j
    # add to x2[i]
    addsd  (%r13, %r10, 8), %xmm0
    movsd  %xmm0, (%r13, %r10, 8)
    inc    %r10
    cmp    %rbp, %r10
    jl     .Lcol_i

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
