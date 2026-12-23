.global jacobi2d
.type jacobi2d, @function
.text

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14        # r14 = tsteps
    movq    %rsi, %r15        # r15 = n
    movq    %rdx, %rbp        # rbp = A
    movq    %rcx, %r12        # r12 = B

    movq    %r15, %r13
    shlq    $3, %r13          # r13 = n * 8 (row stride in bytes)

    vmovupd .L_0_2(%rip), %ymm5

.Lt_loop:
    # ===== Pass 1: read A, write B =====
    movq    %r13, %rax        # i=1 -> offset = 1*stride
    movq    %r15, %r8
    subq    $2, %r8           # r8 = n-2 (interior rows)

.Li1:
    leaq    8(%rbp, %rax), %r9      # center = A + i*stride + 8
    leaq    8(%r12, %rax), %rcx     # dest   = B + i*stride + 8
    movq    %r9, %r10
    subq    %r13, %r10              # up   = center - stride
    movq    %r9, %r11
    addq    %r13, %r11              # down = center + stride

    movq    %r15, %rdx
    subq    $2, %rdx                # rdx = n-2
    movq    %rdx, %rsi
    shrq    $2, %rsi                # rsi = (n-2)/4  AVX iters
    andq    $3, %rdx                # rdx = (n-2)%4  scalar remainder

.Lavx1:
    vmovupd (%r9),   %ymm0
    vmovupd -8(%r9), %ymm1
    vmovupd 8(%r9),  %ymm2
    vmovupd (%r10),  %ymm3
    vmovupd (%r11),  %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rcx
    decq    %rsi
    jnz     .Lavx1

    testq   %rdx, %rdx
    jz      .Lendr1
.Lsc1:
    movsd   (%r9),   %xmm0
    movsd   -8(%r9), %xmm1
    movsd   8(%r9),  %xmm2
    movsd   (%r10),  %xmm3
    movsd   (%r11),  %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lsc1
.Lendr1:

    addq    %r13, %rax
    decq    %r8
    jnz     .Li1

    # ===== Pass 2: read B, write A =====
    movq    %r13, %rax
    movq    %r15, %r8
    subq    $2, %r8

.Li2:
    leaq    8(%r12, %rax), %r9      # center = B + i*stride + 8
    leaq    8(%rbp, %rax), %rcx     # dest   = A + i*stride + 8
    movq    %r9, %r10
    subq    %r13, %r10              # up
    movq    %r9, %r11
    addq    %r13, %r11              # down

    movq    %r15, %rdx
    subq    $2, %rdx
    movq    %rdx, %rsi
    shrq    $2, %rsi
    andq    $3, %rdx

.Lavx2:
    vmovupd (%r9),   %ymm0
    vmovupd -8(%r9), %ymm1
    vmovupd 8(%r9),  %ymm2
    vmovupd (%r10),  %ymm3
    vmovupd (%r11),  %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %r9
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rcx
    decq    %rsi
    jnz     .Lavx2

    testq   %rdx, %rdx
    jz      .Lendr2
.Lsc2:
    movsd   (%r9),   %xmm0
    movsd   -8(%r9), %xmm1
    movsd   8(%r9),  %xmm2
    movsd   (%r10),  %xmm3
    movsd   (%r11),  %xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lsc2
.Lendr2:

    addq    %r13, %rax
    decq    %r8
    jnz     .Li2

    decq    %r14
    jnz     .Lt_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d

.align 32
.L_0_2:
    .double 0.2, 0.2, 0.2, 0.2

.section .note.GNU-stack,"",@progbits
