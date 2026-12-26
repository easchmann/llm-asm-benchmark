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

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # m
    movq    %rdx, %r14          # C pointer
    movq    %rcx, %r15          # A pointer
    movsd   %xmm0, %xmm14       # alpha (callee-saved)
    movsd   %xmm1, %xmm15       # beta (callee-saved)

    # Main computation: for i from 0 to n-1:
    #   for j from 0 to i:
    #       sum = 0
    #       for k from 0 to m-1:
    #           sum += A[i*m+k] * A[j*m+k]
    #       C[i*n+j] = alpha * sum + beta * C[i*n+j]

    xorl    %r8d, %r8d          # i = 0
.Louter_i:
    cmpq    %r12, %r8
    jge     .Ldone

    # A_row_i = A + i*m
    movq    %r15, %rbx
    imulq   %r13, %r8
    leaq    (%rbx,%r8,8), %rbx  # rbx = A + i*m*8

    xorl    %r9d, %r9d          # j = 0
.Linner_j:
    cmpq    %r8, %r9
    jg      .Lnext_i

    # A_row_j = A + j*m
    movq    %r15, %rbp
    imulq   %r13, %r9
    leaq    (%rbp,%r9,8), %rbp  # rbp = A + j*m*8

    # Compute sum = dot(A_row_i, A_row_j) of length m
    # Restore i to original value for later use
    movq    %r8, %rax
    xorq    %rdx, %rdx
    divq    %r13
    movq    %rax, %r8           # restore i

    xorl    %r10d, %r10d        # k = 0
    vxorpd  %ymm4, %ymm4, %ymm4 # vector accumulator
    xorpd   %xmm3, %xmm3        # scalar accumulator

    # Vector loop: process 4 elements at a time
    movq    %r13, %rax
    shrq    $2, %rax            # number of 4-element vectors
.Lvec_dot:
    testq   %rax, %rax
    jz      .Lvec_done
    vmovupd (%rbx,%r10,8), %ymm0
    vmovupd (%rbp,%r10,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r10
    decq    %rax
    jmp     .Lvec_dot
.Lvec_done:
    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm4
    vpermilpd $1, %xmm4, %xmm5
    vaddpd  %xmm4, %xmm5, %xmm3

    # Handle remaining elements (m % 4)
    movq    %r13, %rax
    andq    $3, %rax
.Lrem_dot:
    testq   %rax, %rax
    jz      .Ldot_done
    movsd   (%rbx,%r10,8), %xmm0
    movsd   (%rbp,%r10,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    incq    %r10
    decq    %rax
    jmp     .Lrem_dot
.Ldot_done:

    # Now we have sum in xmm3
    # Compute alpha * sum + beta * C[i*n + j]
    movq    %r8, %rax
    imulq   %r12, %rax          # i*n
    addq    %r9, %rax           # i*n + j
    leaq    (%r14,%rax,8), %rax # address of C[i][j]

    movsd   %xmm14, %xmm0       # alpha
    mulsd   %xmm3, %xmm0        # alpha * sum
    movsd   (%rax), %xmm2       # C[i][j]
    mulsd   %xmm15, %xmm2       # beta * C[i][j]
    addsd   %xmm2, %xmm0        # alpha*sum + beta*C[i][j]
    movsd   %xmm0, (%rax)       # store result

    incq    %r9
    jmp     .Linner_j
.Lnext_i:
    incq    %r8
    jmp     .Louter_i
.Ldone:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size syrk, .-syrk
