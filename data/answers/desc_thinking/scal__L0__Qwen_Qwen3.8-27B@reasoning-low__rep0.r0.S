    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    mov     r8, rdi
    mov     rcx, r8
    and     rcx, -4
    shr     rcx, 2            # rcx = number of 4-element groups

    vmovddup ymm1, xmm0      # ymm1 = [a, a, a, a]

.Lmain:
    test    rcx, rcx
    jz      .Ltail
    vmulpd  ymm2, ymm1, YMMWORD PTR [rsi]
    vmovupd YMMWORD PTR [rsi], ymm2
    add     rsi, 32
    dec     rcx
    jmp     .Lmain

.Ltail:
    mov     r8, rdi
    and     r8, 3             # r8 = remaining elements (0..3)
    test    r8, r8
    jz      .Ldone

    cmp     r8, 2
    jl      .Lscalar1
    vmulpd  xmm1, xmm0, XMMWORD PTR [rsi]
    vmovupd XMMWORD PTR [rsi], xmm1
    add     rsi, 16
    sub     r8, 2

.Lscalar1:
    test    r8, r8
    jz      .Ldone
    vmulsd  xmm1, xmm0, QWORD PTR [rsi]
    movsd   QWORD PTR [rsi], xmm1

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
