    .text
    .globl  scal
    .type   scal, @function
scal:
    # SysV: rdi = n, xmm0 = a, rdx = x
    vbroadcastsd    %xmm0, %ymm0        # ymm0 = (a, a, a, a)

    cmpq    $4, %rdi
    jb      .Lscalar

    movq    %rdi, %rcx
    shrq    $2, %rcx                    # number of 4-element blocks
    andq    $3, %rdi                    # remaining elements

    .p2align 4
.Lvector_loop:
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvector_loop

.Lscalar:
    testq   %rdi, %rdi
    je      .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal

    .section .note.GNU-stack,"",@progbits
