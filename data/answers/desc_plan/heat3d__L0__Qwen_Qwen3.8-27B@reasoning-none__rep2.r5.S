    .globl heat3d
    .text
    .align 16

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # tsteps
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B

    # Precompute n*8 and n*n*8
    movq    %r13, %rax
    salq    $3, %rax        # n*8
    movq    %rax, %rcx      # rcx = n*8
    movq    %r13, %rax
    imulq   %r13, %rax
    salq    $3, %rax        # n*n*8
    movq    %rax, %rbx      # rbx = n*n*8

    # n-2
    movq    %r13, %r11
    subq    $2, %r11        # r11 = n-2

    # Loop count for i and j: n-2
    # We'll use rax for loop variable in i and j loops

    # tsteps loop
    testq   %r12, %r12
    jle     .Lend

.Ltstep:
    testq   %r12, %r12
    jle     .Lend

    # ---------- Pass 1: B = f(A) ----------
    # i from 1 to n-2
    movq    $1, %rax
.Lp1_i:
    cmpq    %r11, %rax
    jg      .Lp1_done

    # r8 = i
    movq    %rax, %r8

    # Compute i * n*n*8
    movq    %r8, %rax
    imulq   %rbx, %rax

    # r9 = A + i*n*n*8
    leaq    (%r14, %rax), %r9
    # r10 = B + i*n*n*8
    leaq    (%r15, %rax), %r10

    # j from 1 to n-2
    movq    $1, %rbp
.Lp1_j:
    cmpq    %r11, %rbp
    jg      .Lp1_inext

    # r8 = j
    movq    %rbp, %r8

    # Compute j * n*8
    movq    %r8, %rax
    imulq   %rcx, %rax

    # rdx = A + i*n*n*8 + j*n*8
    leaq    (%r9, %rax), %rdx
    # rsi = B + i*n*n*8 + j*n*8
    leaq    (%r10, %rax), %rsi

    # k from 1 to n-2
    movq    $1, %r10
.Lp1_k:
    cmpq    %r11, %r10
    jg      .Lp1_jnext

    # k = r10
    # k*8
    movq    %r10, %rax
    salq    $3, %rax

    # Load A[i,j,k]
    leaq    (%rdx, %rax), %r8
    vmovsd  (%r8), %xmm2

    # Load A[i-1,j,k]: offset = k*8 - n*n*8
    movq    %rax, %r9
    subq    %rbx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm3

    # Load A[i+1,j,k]: offset = k*8 + n*n*8
    movq    %rax, %r9
    addq    %rbx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm4

    # Load A[i,j-1,k]: offset = k*8 - n*8
    movq    %rax, %r9
    subq    %rcx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm5

    # Load A[i,j+1,k]: offset = k*8 + n*8
    movq    %rax, %r9
    addq    %rcx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm6

    # Load A[i,j,k-1]: offset = k*8 - 8
    movq    %rax, %r9
    subq    $8, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm7

    # Load A[i,j,k+1]: offset = k*8 + 8
    movq    %rax, %r9
    addq    $8, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm1

    # Sum of 6 neighbors
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3

    # result = 0.125 * sum + 0.25 * center
    # 0.125 = 0x3FC0000000000000
    # 0.25  = 0x3FD0000000000000
    movabsq $0x3FC0000000000000, %r9
    vmovq   %r9, %xmm0
    movabsq $0x3FD0000000000000, %r9
    vmovq   %r9, %xmm1

    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    # Store to B[i,j,k]
    movq    %r10, %r9
    salq    $3, %r9
    leaq    (%rsi, %r9), %r9
    vmovsd  %xmm1, (%r9)

    addq    $1, %r10
    jmp     .Lp1_k

.Lp1_jnext:
    addq    $1, %rbp
    jmp     .Lp1_j

.Lp1_inext:
    addq    $1, %rax
    jmp     .Lp1_i

.Lp1_done:
    # ---------- Pass 2: A = f(B) ----------
    movq    $1, %rax
.Lp2_i:
    cmpq    %r11, %rax
    jg      .Lp2_done

    movq    %rax, %r8

    movq    %r8, %rax
    imulq   %rbx, %rax

    leaq    (%r15, %rax), %r9
    leaq    (%r14, %rax), %r10

    movq    $1, %rbp
.Lp2_j:
    cmpq    %r11, %rbp
    jg      .Lp2_inext

    movq    %rbp, %r8

    movq    %r8, %rax
    imulq   %rcx, %rax

    leaq    (%r9, %rax), %rdx
    leaq    (%r10, %rax), %rsi

    movq    $1, %r10
.Lp2_k:
    cmpq    %r11, %r10
    jg      .Lp2_jnext

    movq    %r10, %rax
    salq    $3, %rax

    leaq    (%rdx, %rax), %r8
    vmovsd  (%r8), %xmm2

    movq    %rax, %r9
    subq    %rbx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm3

    movq    %rax, %r9
    addq    %rbx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm4

    movq    %rax, %r9
    subq    %rcx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm5

    movq    %rax, %r9
    addq    %rcx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm6

    movq    %rax, %r9
    subq    $8, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm7

    movq    %rax, %r9
    addq    $8, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm1

    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3

    movabsq $0x3FC0000000000000, %r9
    vmovq   %r9, %xmm0
    movabsq $0x3FD0000000000000, %r9
    vmovq   %r9, %xmm1

    vmulsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1

    movq    %r10, %r9
    salq    $3, %r9
    leaq    (%rsi, %r9), %r9
    vmovsd  %xmm1, (%r9)

    addq    $1, %r10
    jmp     .Lp2_k

.Lp2_jnext:
    addq    $1, %rbp
    jmp     .Lp2_j

.Lp2_inext:
    addq    $1, %rax
    jmp     .Lp2_i

.Lp2_done:
    decq    %r12
    jmp     .Ltstep

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
