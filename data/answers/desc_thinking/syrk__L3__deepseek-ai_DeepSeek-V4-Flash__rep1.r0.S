# syrk.S — Compute lower triangle: C = alpha * A * A^T + beta * C
    .text
    .globl syrk
    .type syrk, @function

# Arguments:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C (n x n, row-major)
#   rcx = A (n x m, row-major)

syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save arguments in local stack (since we need rdi/rsi for loops)
    movq    %rdi, -24(%rbp)      # n
    movq    %rsi, -16(%rbp)      # m
    movsd   %xmm0, -32(%rbp)     # alpha
    movsd   %xmm1, -40(%rbp)     # beta
    movq    %rdx, -8(%rbp)       # C pointer
    movq    %rcx, 0(%rbp)        # A pointer

    # Check if beta == 0 to skip initialization (optional optimization)
    movsd   -40(%rbp), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jne     .Lbeta_not_zero

    # beta == 0: set lower triangle to zero first
    movq    -24(%rbp), %rcx      # n
    movq    -8(%rbp), %rdx       # C
    xorl    %r8d, %r8d           # i = 0
.Lzero_i_loop:
    cmpq    %rcx, %r8
    jge     .Lzero_done
    xorl    %r9d, %r9d           # j = 0
.Lzero_j_loop:
    cmpq    %r8, %r9
    jg      .Lzero_next_i
    # C[i*n + j] = 0.0
    movq    %rcx, %r10
    imulq   %r8, %r10
    addq    %r9, %r10
    leaq    (%rdx,%r10,8), %r10
    movsd   %xmm2, (%r10)
    incq    %r9
    jmp     .Lzero_j_loop
.Lzero_next_i:
    incq    %r8
    jmp     .Lzero_i_loop
.Lzero_done:

.Lbeta_not_zero:

    # Main computation: for i from 0 to n-1:
    #   for j from 0 to i:
    #       sum = 0
    #       for k from 0 to m-1:
    #           sum += A[i*m+k] * A[j*m+k]
    #       C[i*n+j] = alpha * sum + beta * C[i*n+j]
    movq    -24(%rbp), %rcx      # n
    movq    -16(%rbp), %rsi      # m
    leaq    0(,%rsi,8), %r11     # m*8 byte stride
    leaq    0(,%rcx,8), %r12     # n*8 byte stride

    movq    -8(%rbp), %r13       # C pointer
    movq    0(%rbp), %r14        # A pointer

    xorl    %r8d, %r8d           # i = 0
.Louter_i:
    cmpq    %rcx, %r8
    jge     .Ldone

    # A_row_i = A + i*m
    movq    %r14, %r15
    imulq   %rsi, %r8
    leaq    (%r15,%r8,8), %r15

    xorl    %r9d, %r9d           # j = 0
.Linner_j:
    cmpq    %r8, %r9
    jg      .Lnext_i

    # A_row_j = A + j*m
    movq    %r14, %rbx
    imulq   %rsi, %r9
    leaq    (%rbx,%r9,8), %rbx

    # Compute sum = dot(A_row_i, A_row_j) of length m
    xorl    %r10d, %r10d         # k = 0
    xorpd   %xmm3, %xmm3         # sum = 0.0

    # Use AVX2 for 4 doubles at a time (32 bytes)
    cmpq    $4, %rsi
    jl      .Lscalar_dot

    vxorpd  %ymm4, %ymm4, %ymm4
    movq    %rsi, %rax
    shrq    $2, %rax             # m/4 vector count
    xorl    %r10d, %r10d
.Lvec_dot:
    cmpq    %rax, %r10
    jge     .Lvec_done
    vmovupd (%r15,%r10,32), %ymm0
    vmovupd (%rbx,%r10,32), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    incq    %r10
    jmp     .Lvec_dot
.Lvec_done:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm4
    vpermilpd $1, %xmm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm3
    # Now xmm3 holds the sum of 4-float groups

    # Process remaining elements (m % 4)
    movq    %rsi, %rax
    andq    $3, %rax
    movq    %rax, %r10
    leaq    (%r15,%r10,8), %r15
    leaq    (%rbx,%r10,8), %rbx
    xorl    %r10d, %r10d
.Lrem_dot:
    cmpq    %rax, %r10
    jge     .Ldot_done
    movsd   (%r15,%r10,8), %xmm0
    movsd   (%rbx,%r10,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    incq    %r10
    jmp     .Lrem_dot

.Lscalar_dot:
    xorl    %r10d, %r10d
.Lscalar_loop:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    movsd   (%r15,%r10,8), %xmm0
    movsd   (%rbx,%r10,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    incq    %r10
    jmp     .Lscalar_loop
.Ldot_done:

    # Now we have sum in xmm3
    # Compute alpha * sum + beta * C[i*n + j]
    movsd   -32(%rbp), %xmm0    # alpha
    mulsd   %xmm3, %xmm0
    movsd   -40(%rbp), %xmm1    # beta
    # C[i*n + j]
    movq    -24(%rbp), %r10
    imulq   %r8, %r10
    addq    %r9, %r10
    leaq    (%r13,%r10,8), %r10
    movsd   (%r10), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r10)

    incq    %r9
    jmp     .Linner_j
.Lnext_i:
    incq    %r8
    jmp     .Louter_i
.Ldone:

    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size syrk, .-syrk
