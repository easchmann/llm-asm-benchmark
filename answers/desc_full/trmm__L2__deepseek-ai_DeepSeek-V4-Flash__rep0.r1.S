    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # Align stack to 16 bytes

    # Parameters:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq    %rdi, %r8          # r8 = m
    movq    %rsi, %r9          # r9 = n
    movq    %rdx, %r10         # r10 = A
    movq    %rcx, %r11         # r11 = B

    # Broadcast alpha to all 4 lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Outer loop: for j = 0 to n-1
    xorq    %r14, %r14         # j = 0
.Ln_loop:
    cmpq    %r9, %r14
    jge     .Ldone

    # Inner loop: for i = m-1 down to 0
    movq    %r8, %r15
    decq    %r15               # i = m-1
.Lm_loop:
    cmpq    $0, %r15
    jl      .Lnext_n

    # Compute B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    # Equivalent: alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j], with A[i][i]=1

    # Address of B[i][j]: i*n + j
    movq    %r9, %rax
    imulq   %r15, %rax         # rax = i*n
    addq    %r14, %rax         # rax = i*n + j
    leaq    (%r11,%rax,8), %rbx  # rbx = &B[i][j]

    # Initialize sum with B[i][j] (since A[i][i]=1)
    movsd   (%rbx), %xmm1      # xmm1 = sum (scalar)

    # Loop over k from i+1 to m-1
    movq    %r15, %r13
    incq    %r13               # k = i+1
.Lk_loop:
    cmpq    %r8, %r13
    jge     .Lstore_sum

    # A[k][i] is at A[k*m + i] (row-major)
    # offset = k*m + i
    movq    %r8, %rax
    imulq   %r13, %rax         # rax = k*m
    addq    %r15, %rax         # rax = k*m + i
    movsd   (%r10,%rax,8), %xmm2   # xmm2 = A[k][i]

    # B[k][j] is at B[k*n + j] (row-major)
    # offset = k*n + j
    movq    %r9, %rax
    imulq   %r13, %rax         # rax = k*n
    addq    %r14, %rax         # rax = k*n + j
    movsd   (%r11,%rax,8), %xmm3   # xmm3 = B[k][j]

    # sum += A[k][i] * B[k][j]
    vmulsd  %xmm2, %xmm3, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %r13
    jmp     .Lk_loop

.Lstore_sum:
    # Multiply sum by alpha and store back to B[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rbx)

    decq    %r15
    jmp     .Lm_loop

.Lnext_n:
    incq    %r14
    jmp     .Ln_loop

.Ldone:
    vzeroupper
    # Restore registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   trmm, .-trmm
