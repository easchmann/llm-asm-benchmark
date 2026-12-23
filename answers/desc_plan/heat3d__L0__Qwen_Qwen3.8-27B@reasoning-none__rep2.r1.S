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
    movq    %r13, %r11      # r11 = n-2
    subq    $2, %r11

    # Load constants 0.125 and 0.25 into xmm0 and xmm1
    movq    $0x3FC0000000000000, %rax
    vmovsd  %rax, %xmm0
    movq    $0x3FD0000000000000, %rax
    vmovsd  %rax, %xmm1

.Ltstep:
    testq   %r12, %r12
    jle     .Lend

    # ---------- Pass 1: B = f(A) ----------
    movq    $1, %rax        # i
.Lp1_i:
    cmpq    %r11, %rax      # i > n-2?
    jg      .Lp1_done

    # r8 = i
    movq    %rax, %r8

    # row offset for this i: i * n*n*8
    movq    %r8, %rax
    imulq   %rbx, %rax      # i * n*n*8

    # r9 = A + i*n*n*8
    leaq    (%r14, %rax), %r9
    # r10 = B + i*n*n*8
    leaq    (%r15, %rax), %r10

    movq    $1, %rbp        # j
.Lp1_j:
    cmpq    %r11, %rbp      # j > n-2?
    jg      .Lp1_inext

    # Compute j * n*8
    movq    %rbp, %rax
    imulq   %rcx, %rax      # j * n*8

    # rdx = A + i*n*n*8 + j*n*8 = A[i,j] row
    leaq    (%r9, %rax), %rdx
    # rsi = B + i*n*n*8 + j*n*8 = B[i,j] row
    leaq    (%r10, %rax), %rsi

    # Neighbor rows in A:
    # A[i-1,j]: rdx - n*n*8
    # A[i+1,j]: rdx + n*n*8
    # A[i,j-1]: rdx - n*8
    # A[i,j+1]: rdx + n*8
    
    movq    %rdx, %r10
    subq    %rbx, %r10      # r10 = A[i-1,j]
    movq    %rdx, %r11
    addq    %rbx, %r11      # r11 = A[i+1,j] (overwriting n-2, will reload)
    movq    %rdx, %r12
    subq    %rcx, %r12      # r12 = A[i,j-1] (overwriting tsteps, will reload)
    movq    %rdx, %r13
    addq    %rcx, %r13      # r13 = A[i,j+1] (overwriting n, will reload)

    # Reload n and n-2 if needed? No, we have r11=n-2 saved? No, we overwrote it.
    # I need to be careful. Let me save n and n-2 in safe registers.
    # Let me use %r14 and %r15? No, they are A and B.
    # I'll just compute n-2 on the fly.
    
    # k loop: k = 1 to n-2
    movq    $1, %rsi
.Lp1_k:
    # Load n-2
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rsi
    jg      .Lp1_jnext

    # k = rsi
    # Load A[i,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%rdx, %rax), %rax
    vmovsd  (%rax), %xmm2

    # Load A[i-1,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %rax
    vmovsd  (%rax), %xmm3

    # Load A[i+1,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r11, %rax), %rax
    vmovsd  (%rax), %xmm4

    # Load A[i,j-1,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r12, %rax), %rax
    vmovsd  (%rax), %xmm5

    # Load A[i,j+1,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r13, %rax), %rax
    vmovsd  (%rax), %xmm6

    # Load A[i,j,k-1]
    movq    %rsi, %rax
    salq    $3, %rax
    subq    $8, %rax
    leaq    (%rdx, %rax), %rax
    vmovsd  (%rax), %xmm7

    # Load A[i,j,k+1]
    movq    %rsi, %rax
    salq    $3, %rax
    addq    $8, %rax
    leaq    (%rdx, %rax), %rax
    vmovsd  (%rax), %xmm1

    # Sum neighbors
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    # xmm3 = sum of 6 neighbors

    # result = 0.125 * sum + 0.25 * center
    # xmm0 = 0.125, xmm1 was overwritten. Need to reload 0.25.
    # Let me use different registers for constants.
    # I'll just load them each time to be safe, or use dedicated registers.
    # Let me use xmm1 for 0.25 and reload 0.125 into xmm0.
    
    # Reload 0.125
    movq    $0x3FC0000000000000, %rax
    vmovsd  %rax, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0

    # Load 0.25
    movq    $0x3FD0000000000000, %rax
    vmovsd  %rax, %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1

    vaddsd  %xmm0, %xmm1, %xmm1
    # Store to B[i,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%rsi, %rax), %rax
    vmovsd  %xmm1, (%rax)

    addq    $1, %rsi
    jmp     .Lp1_k

.Lp1_jnext:
    addq    $1, %rbp
    jmp     .Lp1_j

.Lp1_inext:
    addq    $1, %rax
    jmp     .Lp1_i

.Lp1_done:
    # ---------- Pass 2: A = f(B) ----------
    movq    $1, %rax        # i
.Lp2_i:
    # Reload n-2
    movq    %r13, %r11
    subq    $2, %r11
    cmpq    %r11, %rax
    jg      .Lp2_done

    movq    %rax, %r8

    movq    %r8, %rax
    imulq   %rbx, %rax      # i * n*n*8

    # r9 = B + i*n*n*8
    leaq    (%r15, %rax), %r9
    # r10 = A + i*n*n*8
    leaq    (%r14, %rax), %r10

    movq    $1, %rbp        # j
.Lp2_j:
    cmpq    %r11, %rbp
    jg      .Lp2_inext

    movq    %rbp, %rax
    imulq   %rcx, %rax      # j * n*8

    # rdx = B + i*n*n*8 + j*n*8 = B[i,j] row
    leaq    (%r9, %rax), %rdx
    # rsi = A + i*n*n*8 + j*n*8 = A[i,j] row
    leaq    (%r10, %rax), %rsi

    # Neighbor rows in B:
    # B[i-1,j]: rdx - n*n*8
    # B[i+1,j]: rdx + n*n*8
    # B[i,j-1]: rdx - n*8
    # B[i,j+1]: rdx + n*8
    
    movq    %rdx, %r10
    subq    %rbx, %r10      # r10 = B[i-1,j]
    movq    %rdx, %r11
    addq    %rbx, %r11      # r11 = B[i+1,j]
    movq    %rdx, %r12
    subq    %rcx, %r12      # r12 = B[i,j-1]
    movq    %rdx, %r13
    addq    %rcx, %r13      # r13 = B[i,j+1]

    movq    $1, %rsi
.Lp2_k:
    movq    %r13, %rax
    subq    $2, %rax
    cmpq    %rax, %rsi
    jg      .Lp2_jnext

    # k = rsi
    # Load B[i,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%rdx, %rax), %rax
    vmovsd  (%rax), %xmm2

    # Load B[i-1,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r10, %rax), %rax
    vmovsd  (%rax), %xmm3

    # Load B[i+1,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r11, %rax), %rax
    vmovsd  (%rax), %xmm4

    # Load B[i,j-1,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r12, %rax), %rax
    vmovsd  (%rax), %xmm5

    # Load B[i,j+1,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%r13, %rax), %rax
    vmovsd  (%rax), %xmm6

    # Load B[i,j,k-1]
    movq    %rsi, %rax
    salq    $3, %rax
    subq    $8, %rax
    leaq    (%rdx, %rax), %rax
    vmovsd  (%rax), %xmm7

    # Load B[i,j,k+1]
    movq    %rsi, %rax
    salq    $3, %rax
    addq    $8, %rax
    leaq    (%rdx, %rax), %rax
    vmovsd  (%rax), %xmm1

    # Sum neighbors
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3

    # result = 0.125 * sum + 0.25 * center
    movq    $0x3FC0000000000000, %rax
    vmovsd  %rax, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0

    movq    $0x3FD0000000000000, %rax
    vmovsd  %rax, %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1

    vaddsd  %xmm0, %xmm1, %xmm1
    # Store to A[i,j,k]
    movq    %rsi, %rax
    salq    $3, %rax
    leaq    (%rsi, %rax), %rax
    vmovsd  %xmm1, (%rax)

    addq    $1, %rsi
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
