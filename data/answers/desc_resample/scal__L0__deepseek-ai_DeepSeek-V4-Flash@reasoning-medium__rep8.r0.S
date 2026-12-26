.text
.globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0          # ymm0 = {a, a, a, a}

    mov %rdi, %rax                     # rax = n
    mov %rax, %rcx                     # rcx = n
    and $3, %rcx                       # rcx = n % 4 (tail count)
    shr $2, %rax                       # rax = n / 4 (vector count)

    test %rax, %rax
    jz .Ltail

.Lmain:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add $32, %rsi
    dec %rax
    jnz .Lmain

.Ltail:
    test %rcx, %rcx
    jz .Ldone
.Lscalar:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rcx
    jnz .Lscalar

.Ldone:
    vzeroupper
    ret
