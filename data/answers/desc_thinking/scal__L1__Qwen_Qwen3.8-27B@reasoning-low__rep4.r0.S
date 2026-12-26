    .text
    .globl scal
    .type scal, @function

scal:
    mov     rax, rdi              # rax = n
    vmovddup ymm0, xmm0          # ymm0 = [a, a, a, a] (broadcast)

    cmp     rax, 4
    jb      .Ltail

.Lmain:
    vmovupd ymm1, YMMWORD PTR [rsi]
    vmulpd  ymm1, ymm1, ymm0
    vmovupd YMMWORD PTR [rsi], ymm1
    add     rsi, 32
    sub     rax, 4
    cmp     rax, 4
    jae     .Lmain

.Ltail:
    test    rax, rax
    jz      .Ldone

.Ltail_loop:
    vmulsd  xmm1, QWORD PTR [rsi], xmm0
    vmovsd  QWORD PTR [rsi], xmm1
    add     rsi, 8
    dec     rax
    jnz     .Ltail_loop

.Ldone:
    ret

    .size scal, .-scal
