    .text
    .globl  scal
    .type   scal, @function
scal:
    # SysV ABI: rdi = n, xmm0 = a, rsi = x
    vbroadcastsd    %xmm0, %ymm0    # ymm0 = (a, a, a, a); xmm0 still holds a

    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = number of 4-element blocks
    andq    $3, %rdi                # rdi = remaining elements (n % 4)

    testq   %rcx, %rcx
    je      .Lscalar

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jne     .Lvector_loop

.Lscalar:
    testq   %rdi, %rdi
    je      .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
