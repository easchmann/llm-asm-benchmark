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

    # Load constants 0.125 and 0.25
    # 0.125 = 0x3FC0000000000000
    # 0.25  = 0x3FD0000000000000
    
    movabsq $0x3FC0000000000000, %rax
    vmovq   %rax, %xmm0       # xmm0 = 0.125
    movabsq $0x3FD0000000000000, %rax
    vmovq   %rax, %xmm1       # xmm1 = 0.25

.Ltstep:
    testq   %r12, %r12
    jle     .Lend

    # ---------- Pass 1: B = f(A) ----------
    movq    $1, %rax          # i
.Lp1_i:
    cmpq    %r11, %rax        # i > n-2?
    jg      .Lp1_done

    # r8 = i
    movq    %rax, %r8

    # row offset for this i: i * n*n*8
    movq    %r8, %rax
    imulq   %rbx, %rax        # i * n*n*8

    # r9 = A + i*n*n*8
    leaq    (%r14, %rax), %r9
    # r10 = B + i*n*n*8
    leaq    (%r15, %rax), %r10

    movq    $1, %rbp          # j
.Lp1_j:
    cmpq    %r11, %rbp        # j > n-2?
    jg      .Lp1_inext

    # Compute j * n*8
    movq    %rbp, %rax
    imulq   %rcx, %rax        # j * n*8

    # rdx = A + i*n*n*8 + j*n*8 = A[i,j] row
    leaq    (%r9, %rax), %rdx
    # rsi = B + i*n*n*8 + j*n*8 = B[i,j] row
    leaq    (%r10, %rax), %rsi

    # k loop: k = 1 to n-2
    movq    $1, %r10          # k = r10
.Lp1_k:
    # Compare k with n-2
    cmpq    %r11, %r10
    jg      .Lp1_jnext

    # k = r10
    # Compute k*8
    movq    %r10, %rax
    salq    $3, %rax          # rax = k*8

    # Load A[i,j,k] (center)
    leaq    (%rdx, %rax), %r8
    vmovsd  (%r8), %xmm2

    # Load A[i-1,j,k]
    leaq    (%rdx, %rax, 1, -%rbx), %r9   # This won't work with negative immediate in lea like this
    # Let me do it differently:
    movq    %rax, %r9
    subq    %rbx, %r9                 # r9 = k*8 - n*n*8
    leaq    (%rdx, %r9), %r9          # r9 = A[i-1,j,k]
    vmovsd  (%r9), %xmm3

    # Load A[i+1,j,k]
    movq    %rax, %r9
    addq    %rbx, %r9                 # r9 = k*8 + n*n*8
    leaq    (%rdx, %r9), %r9          # r9 = A[i+1,j,k]
    vmovsd  (%r9), %xmm4

    # Load A[i,j-1,k]
    movq    %rax, %r9
    subq    %rcx, %r9                 # r9 = k*8 - n*8
    leaq    (%rdx, %r9), %r9          # r9 = A[i,j-1,k]
    vmovsd  (%r9), %xmm5

    # Load A[i,j+1,k]
    movq    %rax, %r9
    addq    %rcx, %r9                 # r9 = k*8 + n*8
    leaq    (%rdx, %r9), %r9          # r9 = A[i,j+1,k]
    vmovsd  (%r9), %xmm6

    # Load A[i,j,k-1]
    movq    %rax, %r9
    subq    $8, %r9                   # r9 = (k-1)*8
    leaq    (%rdx, %r9), %r9          # r9 = A[i,j,k-1]
    vmovsd  (%r9), %xmm7

    # Load A[i,j,k+1]
    movq    %rax, %r9
    addq    $8, %r9                   # r9 = (k+1)*8
    leaq    (%rdx, %r9), %r9          # r9 = A[i,j,k+1]
    vmovsd  (%r9), %xmm1

    # Sum neighbors: xmm3 + xmm4 + xmm5 + xmm6 + xmm7 + xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    # xmm3 = sum of 6 neighbors

    # result = 0.125 * sum + 0.25 * center
    # xmm0 = 0.125, xmm1 was overwritten with A[i,j,k+1]. We need to reload 0.25.
    
    # Reload 0.25 into xmm1
    movabsq $0x3FD0000000000000, %r9
    vmovq   %r9, %xmm1       # xmm1 = 0.25

    # 0.125 is in xmm0
    vmulsd  %xmm3, %xmm0, %xmm0   # xmm0 = 0.125 * sum
    vmulsd  %xmm2, %xmm1, %xmm1   # xmm1 = 0.25 * center
    vaddsd  %xmm0, %xmm1, %xmm1   # xmm1 = result

    # Store to B[i,j,k]
    # B[i,j,k] is at rsi + k*8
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
    movq    $1, %rax          # i
.Lp2_i:
    cmpq    %r11, %rax        # i > n-2?
    jg      .Lp2_done

    # r8 = i
    movq    %rax, %r8

    # row offset for this i: i * n*n*8
    movq    %r8, %rax
    imulq   %rbx, %rax        # i * n*n*8

    # r9 = B + i*n*n*8
    leaq    (%r15, %rax), %r9
    # r10 = A + i*n*n*8
    leaq    (%r14, %rax), %r10

    movq    $1, %rbp          # j
.Lp2_j:
    cmpq    %r11, %rbp        # j > n-2?
    jg      .Lp2_inext

    # Compute j * n*8
    movq    %rbp, %rax
    imulq   %rcx, %rax        # j * n*8

    # rdx = B + i*n*n*8 + j*n*8 = B[i,j] row
    leaq    (%r9, %rax), %rdx
    # rsi = A + i*n*n*8 + j*n*8 = A[i,j] row
    leaq    (%r10, %rax), %rsi

    # k loop: k = 1 to n-2
    movq    $1, %r10          # k = r10
.Lp2_k:
    cmpq    %r11, %r10
    jg      .Lp2_jnext

    # k = r10
    # Compute k*8
    movq    %r10, %rax
    salq    $3, %rax          # rax = k*8

    # Load B[i,j,k] (center)
    leaq    (%rdx, %rax), %r8
    vmovsd  (%r8), %xmm2

    # Load B[i-1,j,k]
    movq    %rax, %r9
    subq    %rbx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm3

    # Load B[i+1,j,k]
    movq    %rax, %r9
    addq    %rbx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm4

    # Load B[i,j-1,k]
    movq    %rax, %r9
    subq    %rcx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm5

    # Load B[i,j+1,k]
    movq    %rax, %r9
    addq    %rcx, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm6

    # Load B[i,j,k-1]
    movq    %rax, %r9
    subq    $8, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm7

    # Load B[i,j,k+1]
    movq    %rax, %r9
    addq    $8, %r9
    leaq    (%rdx, %r9), %r9
    vmovsd  (%r9), %xmm1

    # Sum neighbors
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3

    # Reload 0.25 into xmm1
    movabsq $0x3FD0000000000000, %r9
    vmovq   %r9, %xmm1       # xmm1 = 0.25

    # 0.125 is in xmm0
    vmulsd  %xmm3, %xmm0, %xmm0   # xmm0 = 0.125 * sum
    vmulsd  %xmm2, %xmm1, %xmm1   # xmm1 = 0.25 * center
    vaddsd  %xmm0, %xmm1, %xmm1   # xmm1 = result

    # Store to A[i,j,k]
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
