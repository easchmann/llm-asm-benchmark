    .text
    .globl popcount
    .type popcount, @function

// void popcount(long n, const unsigned long *a, long *counts)
// rdi = n, rsi = a, rdx = counts
popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %rbx          // rbx = n
    movq    %rsi, %r12          // r12 = a
    movq    %rdx, %r13          // r13 = counts
    xorq    %r14, %r14          // i = 0

    // load masks for SWAR into registers (YMM)
    // We use ymm6-ymm10 for constants.
    vmovdqa .Lmask1(%rip), %ymm6   // 0x5555555555555555
    vmovdqa .Lmask2(%rip), %ymm7   // 0x3333333333333333
    vmovdqa .Lmask3(%rip), %ymm8   // 0x0F0F0F0F0F0F0F0F
    vmovdqa .Lmask4(%rip), %ymm9   // 0x00FF00FF00FF00FF
    vmovdqa .Lmask5(%rip), %ymm10  // 0x0000FFFF0000FFFF

    // main loop: 4 elements per iteration
    cmpq    $4, %rbx
    jb      .Lremainder

.Lmain_loop:
    vmovdqu (%r12,%r14,8), %ymm0
    // SWAR popcount on each 64-bit lane
    // step 1: x = x - ((x >> 1) & mask1)
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm6, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0
    // step 2: (x & mask2) + ((x>>2) & mask2)
    vpand   %ymm7, %ymm0, %ymm1
    vpsrlq  $2, %ymm0, %ymm2
    vpand   %ymm7, %ymm2, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm0
    // step 3: (x + (x>>4)) & mask3
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm8, %ymm0, %ymm0
    // step 4: (x + (x>>8)) & mask4
    vpsrlq  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm9, %ymm0, %ymm0
    // step 5: (x + (x>>16)) & mask5
    vpsrlq  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm10, %ymm0, %ymm0
    // step 6: x + (x>>32)
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    vmovdqu %ymm0, (%r13,%r14,8)

    addq    $4, %r14
    subq    $4, %rbx
    cmpq    $4, %rbx
    jae     .Lmain_loop

.Lremainder:
    // handle remaining 2 elements if rbx >= 2
    cmpq    $2, %rbx
    jb      .Llast_one

    // 128-bit SSE2 path
    vmovdqu (%r12,%r14,8), %xmm0
    // same SWAR steps on xmm, reload masks (use only lower 128 bits)
    vmovdqa .Lmask1(%rip), %xmm6
    vmovdqa .Lmask2(%rip), %xmm7
    vmovdqa .Lmask3(%rip), %xmm8
    vmovdqa .Lmask4(%rip), %xmm9
    vmovdqa .Lmask5(%rip), %xmm10

    vpsrlq  $1, %xmm0, %xmm1
    vpand   %xmm6, %xmm1, %xmm1
    vpsubq  %xmm1, %xmm0, %xmm0

    vpand   %xmm7, %xmm0, %xmm1
    vpsrlq  $2, %xmm0, %xmm2
    vpand   %xmm7, %xmm2, %xmm2
    vpaddq  %xmm1, %xmm2, %xmm0

    vpsrlq  $4, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpand   %xmm8, %xmm0, %xmm0

    vpsrlq  $8, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpand   %xmm9, %xmm0, %xmm0

    vpsrlq  $16, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0
    vpand   %xmm10, %xmm0, %xmm0

    vpsrlq  $32, %xmm0, %xmm1
    vpaddq  %xmm1, %xmm0, %xmm0

    vmovdqu %xmm0, (%r13,%r14,8)

    addq    $2, %r14
    subq    $2, %rbx

.Llast_one:
    testq   %rbx, %rbx
    jz      .Ldone

    // scalar for last element
    movq    (%r12,%r14,8), %rax
    // SWAR in 64-bit register
    movq    %rax, %rcx
    shrq    $1, %rcx
    movabsq $0x5555555555555555, %rdx
    andq    %rdx, %rcx
    subq    %rcx, %rax

    movabsq $0x3333333333333333, %rcx
    movq    %rax, %rdx
    andq    %rcx, %rdx
    shrq    $2, %rax
    andq    %rcx, %rax
    addq    %rdx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    movabsq $0x0F0F0F0F0F0F0F0F, %rcx
    andq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax
    movabsq $0x00FF00FF00FF00FF, %rcx
    andq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax
    movabsq $0x0000FFFF0000FFFF, %rcx
    andq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax

    movq    %rax, (%r13,%r14,8)

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 32
.Lmask1:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask2:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask3:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.Lmask4:
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
.Lmask5:
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
    .size popcount, .-popcount
