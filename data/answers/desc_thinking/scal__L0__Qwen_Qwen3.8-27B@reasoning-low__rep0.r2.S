.text
.globl scal
.type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    mov     r8, rdi
    mov     rcx, r8
    and     rcx, -4
    shr     rcx, 2            # rcx = number of 4-element groups (ymm)

    vmovddup ymm1, xmm0      # ymm1 = [a, a, a, a]

.Lmain:
    test    rcx, rcx
    jz      .Ltail
    vmulpd  ymm1, (rsi), ymm2
    vmovupd ymm2, (rsi)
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
    vmulpd  xmm0, (rsi), xmm1
    vmovupd xmm1, (rsi)
    add     rsi, 16
    sub     r8, 2

.Lscalar1:
    test    r8, r8
    jz      .Ldone
    vmulsd  (rsi), xmm0, xmm1
    movsd   xmm1, (rsi)

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
