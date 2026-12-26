.section .rodata
.align 32
.LC0:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125

.text
.globl heat3d
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = tsteps
    movq    %rsi, %r15        # r15 = n
    # rdx = A, rcx = B

    # rbx = n*n*8 (i-stride in bytes)
    movq    %r15, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    movq    %rax, %rbx

    # rbp = n*8 (j-stride in bytes)
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %rbp

    vmovupd .LC0(%rip), %ymm0

    # r10 = A[1,1,1] = A + (n+1)*n*8 + 8
    leaq    8(%rdx, %rbx, 1), %r10
    addq    %rbp, %r10
    # r11 = B[1,1,1]
    leaq    8(%rcx, %rbx, 1), %r11
    addq    %rbp, %r11

.Lt_loop:
    # ===== Sweep 1: read A, write B =====
    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2 (i counter)

.Li1:
    movq    %r15, %rdx
    subq    $2, %rdx              # rdx = n-2 (j counter)

.Lj1:
    # r10 = A[i,j,1], r11 = B[i,j,1]
    pushq   %rax
    pushq   %rdx

    movq    %r10, %rcx            # rcx = A[i,j,1] (read center)
    movq    %r11, %r8             # r8  = B[i,j,1] (write)
    movq    %r10, %r9
    subq    %rbx, %r9             # r9  = A[i-1,j,1]
    movq    %r10, %r12
    subq    %rbp, %r12            # r12 = A[i,j-1,1]

    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2 (k count)

    movq    %rax, %r13
    shrq    $2, %r13              # r13 = AVX iterations
    andq    $3, %rax              # rax = remainder (tail count)

    testq   %r13, %r13
    jz      .Lk1_tail

.Lk1_avx:
    vmovupd (%rcx), %ymm1                 # A[i,j,k..k+3]
    vmovupd (%rcx, %rbx, 1), %ymm2        # A[i+1,j,k..k+3]
    vmovupd (%r9), %ymm3                  # A[i-1,j,k..k+3]
    vmovupd (%rcx, %rbp, 1), %ymm4        # A[i,j+1,k..k+3]
    vmovupd (%r12), %ymm5                 # A[i,j-1,k..k+3]
    vmovupd 8(%rcx), %ymm6                # A[i,j,k+1..k+4]
    vmovupd -8(%rcx), %ymm7               # A[i,j,k-1..k+2]

    vaddpd  %ymm1, %ymm1, %ymm1           # 2*center
    vaddpd  %ymm2, %ymm1, %ymm1           # + A[i+1]
    vaddpd  %ymm3, %ymm1, %ymm1           # + A[i-1]
    vaddpd  %ymm4, %ymm1, %ymm1           # + A[j+1]
    vaddpd  %ymm5, %ymm1, %ymm1           # + A[j-1]
    vaddpd  %ymm6, %ymm1, %ymm1           # + A[k+1]
    vaddpd  %ymm7, %ymm1, %ymm1           # + A[k-1]
    vmulpd  %ymm0, %ymm1, %ymm1           # * 0.125

    vmovupd %ymm1, (%r8)

    addq    $32, %rcx
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r12
    decq    %r13
    jnz     .Lk1_avx

.Lk1_tail:
    testq   %rax, %rax
    jz      .Lk1_done

.Lk1_t:
    movsd   (%rcx), %xmm1
    movsd   (%rcx, %rbx, 1), %xmm2
    movsd   (%r9), %xmm3
    movsd   (%rcx, %rbp, 1), %xmm4
    movsd   (%r12), %xmm5
    movsd   8(%rcx), %xmm6
    movsd   -8(%rcx), %xmm7

    addsd   %xmm1, %xmm1                  # 2*center
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    addsd   %xmm7, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r12
    decq    %rax
    jnz     .Lk1_t

.Lk1_done:
    popq    %rdx
    popq    %rax

    addq    %rbp, %r10
    addq    %rbp, %r11
    decq    %rdx
    jnz     .Lj1

    addq    %rbx, %r10
    addq    %rbx, %r11
    decq    %rax
    jnz     .Li1

    # ===== Sweep 2: read B, write A =====
    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2 (i counter)

    # r10 = B[1,1,1], r11 = A[1,1,1]
    leaq    8(%rcx, %rbx, 1), %r10
    addq    %rbp, %r10
    leaq    8(%rdx, %rbx, 1), %r11
    addq    %rbp, %r11

.Li2:
    movq    %r15, %rdx
    subq    $2, %rdx              # rdx = n-2 (j counter)

.Lj2:
    # r10 = B[i,j,1], r11 = A[i,j,1]
    pushq   %rax
    pushq   %rdx

    movq    %r10, %rcx            # rcx = B[i,j,1] (read center)
    movq    %r11, %r8             # r8  = A[i,j,1] (write)
    movq    %r10, %r9
    subq    %rbx, %r9             # r9  = B[i-1,j,1]
    movq    %r10, %r12
    subq    %rbp, %r12            # r12 = B[i,j-1,1]

    movq    %r15, %rax
    subq    $2, %rax              # rax = n-2 (k count)

    movq    %rax, %r13
    shrq    $2, %r13              # r13 = AVX iterations
    andq    $3, %rax              # rax = remainder

    testq   %r13, %r13
    jz      .Lk2_tail

.Lk2_avx:
    vmovupd (%rcx), %ymm1
    vmovupd (%rcx, %rbx, 1), %ymm2
    vmovupd (%r9), %ymm3
    vmovupd (%rcx, %rbp, 1), %ymm4
    vmovupd (%r12), %ymm5
    vmovupd 8(%rcx), %ymm6
    vmovupd -8(%rcx), %ymm7

    vaddpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r8)

    addq    $32, %rcx
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r12
    decq    %r13
    jnz     .Lk2_avx

.Lk2_tail:
    testq   %rax, %rax
    jz      .Lk2_done

.Lk2_t:
    movsd   (%rcx), %xmm1
    movsd   (%rcx, %rbx, 1), %xmm2
    movsd   (%r9), %xmm3
    movsd   (%rcx, %rbp, 1), %xmm4
    movsd   (%r12), %xmm5
    movsd   8(%rcx), %xmm6
    movsd   -8(%rcx), %xmm7

    addsd   %xmm1, %xmm1
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1
    addsd   %xmm7, %xmm1
    mulsd   %xmm0, %xmm1

    movsd   %xmm1, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r12
    decq    %rax
    jnz     .Lk2_t

.Lk2_done:
    popq    %rdx
    popq    %rax

    addq    %rbp, %r10
    addq    %rbp, %r11
    decq    %rdx
    jnz     .Lj2

    addq    %rbx, %r10
    addq    %rbx, %r11
    decq    %rax
    jnz     .Li2

    decq    %r14
    jnz     .Lt_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
