# popcount.S
# void popcount(long n, const unsigned long *a, long *counts)

    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx

    movq    %rdi, %rcx              # rcx = n
    testq   %rcx, %rcx
    jle     .Ldone

    movq    %rcx, %r9
    shrq    $2, %r9                 # r9 = n / 4
    andq    $3, %rcx                # rcx = n % 4

    testq   %r9, %r9
    jz      .Lscalar_loop

    # Build constants in ymm4 (0x55..), ymm5 (0x33..), ymm6 (0x0F..)
    movabsq $0x5555555555555555, %rax
    vmovq   %rax, %xmm4
    vpbroadcastq %xmm4, %ymm4

    movabsq $0x3333333333333333, %rax
    vmovq   %rax, %xmm5
    vpbroadcastq %xmm5, %ymm5

    movabsq $0x0F0F0F0F0F0F0F0F, %rax
    vmovq   %rax, %xmm6
    vpbroadcastq %xmm6, %ymm6

    vpxor   %ymm7, %ymm7, %ymm7

.Lvector_loop:
    vmovdqu (%rsi), %ymm0

    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpand   %ymm4, %ymm0, %ymm0
    vpsubb  %ymm1, %ymm0, %ymm0

    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm5, %ymm1, %ymm1
    vpand   %ymm5, %ymm0, %ymm0
    vpaddb  %ymm1, %ymm0, %ymm0

    vpsrlq  $4, %ymm0, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0
    vpand   %ymm6, %ymm0, %ymm0

    vpsadbw %ymm7, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %r9
    jnz     .Lvector_loop

    vzeroupper

.Lscalar_loop:
    testq   %rcx, %rcx
    jz      .Ldone

    movq    (%rsi), %rax

    movq    %rax, %rbx
    shrq    $1, %rbx
    movabsq $0x5555555555555555, %r8
    andq    %r8, %rbx
    andq    %r8, %rax
    subq    %rbx, %rax

    movq    %rax, %rbx
    shrq    $2, %rbx
    movabsq $0x3333333333333333, %r8
    andq    %r8, %rbx
    andq    %r8, %rax
    addq    %rbx, %rax

    movq    %rax, %rbx
    shrq    $4, %rbx
    addq    %rbx, %rax
    movabsq $0x0F0F0F0F0F0F0F0F, %r8
    andq    %r8, %rax

    movq    %rax, %rbx
    shrq    $32, %rbx
    addq    %rbx, %rax
    movq    %rax, %rbx
    shrq    $16, %rbx
    addq    %rbx, %rax
    movq    %rax, %rbx
    shrq    $8, %rbx
    addq    %rbx, %rax
    andq    $0xFF, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    popq    %rbx
    popq    %rbp
    ret

    .size popcount, .-popcount
