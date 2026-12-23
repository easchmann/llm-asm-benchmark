.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0      # broadcast a into both halves of xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # broadcast into ymm0 (4 doubles)

    movq    %rdi, %rcx
    movq    %rsi, %rax

    # process 4 doubles at a time using AVX
    movq    %rcx, %rdx
    shrq    $2, %rdx           # number of 4-element chunks
    testq   %rdx, %rdx
    jz      .Ltail_setup

.Lmain_loop:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    decq    %rdx
    jnz     .Lmain_loop

.Ltail_setup:
    andq    $3, %rcx           # remaining elements (0..3)
    testq   %rcx, %rcx
    jz      .Lend

.Ltail_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Ltail_loop

.Lend:
    vzeroupper
.Ldone:
    ret
