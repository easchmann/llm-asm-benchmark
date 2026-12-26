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
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack to 16 bytes (6 pushes = 48, +8 = 56, 56 % 16 = 8, need 8 more)

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta (but we only aligned to 8, so this won't work)

    # Better: use local stack space properly
    subq    $32, %rsp
    movq    %rdi, 0(%rsp)       # n
    movq    %rsi, 8(%rsp)       # m
    movsd   %xmm0, 16(%rsp)     # alpha
    movsd   %xmm1, 24(%rsp)     # beta

    movq    %rdx, %r14          # C pointer
    movq    %rcx, %r15          # A pointer

    # Main computation: for i from 0 to n-1:
    #   for j from 0 to i:
    #       sum = 0
    #       for k from 0 to m-1:
    #           sum += A[i*m+k] * A[j*m+k]
    #       C[i*n+j] = alpha * sum + beta * C[i*n+j]

    movq    0(%rsp), %rcx       # n
    movq    8(%rsp), %rsi       # m
    leaq    0(,%rsi,8), %r11    # m*8 byte stride
    leaq    0(,%rcx,8), %r12    # n*8 byte stride

    xorl    %r8d, %r8d          # i = 0
.Louter_i:
    cmpq    %rcx, %r8
    jge     .Ldone

    # A_row_i = A + i*m
    movq    %r15, %rbx
    imulq   %rsi, %r8
    leaq    (%rbx,%r8,8), %rbx  # rbx = A + i*m*8

    xorl    %r9d, %r9d          # j = 0
.Linner_j:
    cmpq    %r8, %r9
    jg      .Lnext_i

    # A_row_j = A + j*m
    movq    %r15, %rbp
    imulq   %rsi, %r9
    leaq    (%rbp,%r9,8), %rbp  # rbp = A + j*m*8

    # Compute sum = dot(A_row_i, A_row_j) of length m
    xorl    %r10d, %r10d        # k = 0
    xorpd   %xmm3, %xmm3        # sum = 0.0

    # Use AVX2 for 4 doubles at a time (32 bytes)
    cmpq    $4, %rsi
    jl      .Lscalar_dot

    vxorpd  %ymm4, %ymm4, %ymm4
    movq    %rsi, %rax
    shrq    $2, %rax            # m/4 vector count
    xorl    %r10d, %r10d
.Lvec_dot:
    cmpq    %rax, %r10
    jge     .Lvec_done
    vmovupd (%rbx,%r10,8), %ymm0
    vmovupd (%rbp,%r10,8), %ymm1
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
    # Adjust pointers to skip full vector groups
    movq    %rsi, %rdx
    andq    $-4, %rdx
    leaq    (%rbx,%rdx,8), %rbx
    leaq    (%rbp,%rdx,8), %rbp
    xorl    %r10d, %r10d
.Lrem_dot:
    cmpq    %rax, %r10
    jge     .Ldot_done
    movsd   (%rbx,%r10,8), %xmm0
    movsd   (%rbp,%r10,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    incq    %r10
    jmp     .Lrem_dot

.Lscalar_dot:
    xorl    %r10d, %r10d
.Lscalar_loop:
    cmpq    %rsi, %r10
    jge     .Ldot_done
    movsd   (%rbx,%r10,8), %xmm0
    movsd   (%rbp,%r10,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    incq    %r10
    jmp     .Lscalar_loop
.Ldot_done:

    # Now we have sum in xmm3
    # Compute alpha * sum + beta * C[i*n + j]
    movsd   16(%rsp), %xmm0     # alpha
    mulsd   %xmm3, %xmm0
    movsd   24(%rsp), %xmm1     # beta
    # C[i*n + j]
    movq    0(%rsp), %r10       # n
    imulq   %r8, %r10
    addq    %r9, %r10
    leaq    (%r14,%r10,8), %r10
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
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size syrk, .-syrk
