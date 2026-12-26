.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0        # broadcast a to all 4 lanes of ymm0

    mov %rdi, %rcx
    shr $2, %rcx                     # rcx = n / 4
    test %rcx, %rcx
    jz .Lremainder

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add $32, %rsi
    dec %rcx
    jnz .Lvector_loop

.Lremainder:
    and $3, %rdi                     # rdi = n % 4
    jz .Ldone

.Lscalar_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add $8, %rsi
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
