    .section .rodata
    .align 32
.Lc0125:
    .quad 0x3fc0000000000000
    .quad 0x3fc0000000000000
    .quad 0x3fc0000000000000
    .quad 0x3fc0000000000000
.Lc025:
    .quad 0x3fd0000000000000
    .quad 0x3fd0000000000000
    .quad 0x3fd0000000000000
    .quad 0x3fd0000000000000

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    movq    %rdi, -8(%rsp)    # tsteps
    movq    %rsi, %r12        # n
    movq    %rdx, %rbx        # A
    movq    %rcx, %r14        # B

    # r13 = n*n*8 (i-stride in bytes)
    movq    %r12, %rax
    imulq   %rax, %rax
    salq    $3, %rax
    movq    %rax, %r13

    # r15 = n*8 (j-stride in bytes)
    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, %r15

    # Load YMM constants
    vmovapd .Lc0125(%rip), %ymm0
    vmovapd .Lc025(%rip), %ymm1

.Ltstep:
    # ===== Pass 1: B[i][j][k] = f(A) =====
    movq    $1, %rax
.Li_p1:
    movq    $1, %rcx
.Lj_p1:
    # offset = i * i_str + j * j_str + 8
    movq    %rax, %r8
    imulq   %r13, %r8
    movq    %rcx, %r9
    imulq   %r15, %r9
    addq    %r9, %r8
    addq    $8, %r8

    leaq    (%rbx, %r8, 1), %rdi      # rdi = &A[i][j][1]
    leaq    (%r14, %r8, 1), %rsi      # rsi = &B[i][j][1]

    movq    %rdi, %r8
    subq    %r13, %r8                  # r8  = &A[i-1][j][1]
    movq    %rdi, %r9
    addq    %r13, %r9                  # r9  = &A[i+1][j][1]
    movq    %rdi, %r10
    subq    %r15, %r10                 # r10 = &A[i][j-1][1]
    movq    %rdi, %r11
    addq    %r15, %r11                 # r11 = &A[i][j+1][1]

    # Vector loop: (n-2)/4 iterations of 4 doubles
    movq    %r12, %rdx
    subq    $2, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    jz      .Lscal_p1

.Lvec_p1:
    vmovupd 0(%rdi), %ymm2
    vmovupd -8(%rdi), %ymm3
    vmovupd 8(%rdi), %ymm4
    vmovupd 0(%r8), %ymm5
    vmovupd 0(%r9), %ymm6
    vmovupd 0(%r10), %ymm7
    vmovupd 0(%r11), %ymm8

    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm3, %ymm3

    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2

    vmovupd %ymm2, 0(%rsi)

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rdx
    jnz     .Lvec_p1

.Lscal_p1:
    movq    %r12, %rdx
    subq    $2, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Ljdone_p1

.Lscalloop_p1:
    movsd   0(%rdi), %xmm2
    movsd   -8(%rdi), %xmm3
    movsd   8(%rdi), %xmm4
    movsd   0(%r8), %xmm5
    movsd   0(%r9), %xmm6
    movsd   0(%r10), %xmm7
    movsd   0(%r11), %xmm8

    addsd   %xmm4, %xmm3
    addsd   %xmm5, %xmm3
    addsd   %xmm6, %xmm3
    addsd   %xmm7, %xmm3
    addsd   %xmm8, %xmm3
    mulsd   .Lc0125(%rip), %xmm3
    mulsd   .Lc025(%rip), %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 0(%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    decq    %rdx
    jnz     .Lscalloop_p1

.Ljdone_p1:
    addq    $1, %rcx
    movq    %r12, %r9
    subq    $2, %r9
    cmpq    %r9, %rcx
    jle     .Lj_p1

    addq    $1, %rax
    movq    %r12, %r9
    subq    $2, %r9
    cmpq    %r9, %rax
    jle     .Li_p1

    # ===== Pass 2: A[i][j][k] = f(B) =====
    movq    $1, %rax
.Li_p2:
    movq    $1, %rcx
.Lj_p2:
    movq    %rax, %r8
    imulq   %r13, %r8
    movq    %rcx, %r9
    imulq   %r15, %r9
    addq    %r9, %r8
    addq    $8, %r8

    leaq    (%r14, %r8, 1), %rdi      # rdi = &B[i][j][1] (source)
    leaq    (%rbx, %r8, 1), %rsi      # rsi = &A[i][j][1] (dest)

    movq    %rdi, %r8
    subq    %r13, %r8
    movq    %rdi, %r9
    addq    %r13, %r9
    movq    %rdi, %r10
    subq    %r15, %r10
    movq    %rdi, %r11
    addq    %r15, %r11

    movq    %r12, %rdx
    subq    $2, %rdx
    shrq    $2, %rdx
    testq   %rdx, %rdx
    jz      .Lscal_p2

.Lvec_p2:
    vmovupd 0(%rdi), %ymm2
    vmovupd -8(%rdi), %ymm3
    vmovupd 8(%rdi), %ymm4
    vmovupd 0(%r8), %ymm5
    vmovupd 0(%r9), %ymm6
    vmovupd 0(%r10), %ymm7
    vmovupd 0(%r11), %ymm8

    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm3, %ymm3

    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm3, %ymm2, %ymm2

    vmovupd %ymm2, 0(%rsi)

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    decq    %rdx
    jnz     .Lvec_p2

.Lscal_p2:
    movq    %r12, %rdx
    subq    $2, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Ljdone_p2

.Lscalloop_p2:
    movsd   0(%rdi), %xmm2
    movsd   -8(%rdi), %xmm3
    movsd   8(%rdi), %xmm4
    movsd   0(%r8), %xmm5
    movsd   0(%r9), %xmm6
    movsd   0(%r10), %xmm7
    movsd   0(%r11), %xmm8

    addsd   %xmm4, %xmm3
    addsd   %xmm5, %xmm3
    addsd   %xmm6, %xmm3
    addsd   %xmm7, %xmm3
    addsd   %xmm8, %xmm3
    mulsd   .Lc0125(%rip), %xmm3
    mulsd   .Lc025(%rip), %xmm2
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 0(%rsi)

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    decq    %rdx
    jnz     .Lscalloop_p2

.Ljdone_p2:
    addq    $1, %rcx
    movq    %r12, %r9
    subq    $2, %r9
    cmpq    %r9, %rcx
    jle     .Lj_p2

    addq    $1, %rax
    movq    %r12, %r9
    subq    $2, %r9
    cmpq    %r9, %rax
    jle     .Li_p2

    decq    -8(%rsp)
    jnz     .Ltstep

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size heat3d, .-heat3d
