.globl scal
scal:
    # System V: rdi = n, xmm0 = a, rsi = x
    vmovsd %xmm0, %xmm0, %xmm2   # save a (register-to-register)

    cmp $4, %rdi
    jl .Lscalar_loop

    vbroadcastsd %xmm2, %ymm1
    xor %rax, %rax
.Lvector_loop:
    lea 4(%rax), %rcx
    cmp %rcx, %rdi
    jl .Lvector_done
    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    add $4, %rax
    jmp .Lvector_loop

.Lvector_done:
    cmp %rax, %rdi
    je .Ldone
    jmp .Lscalar_tail

.Lscalar_loop:
    xor %rax, %rax
.Lscalar_tail:
    cmp %rax, %rdi
    je .Ldone
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    jmp .Lscalar_tail

.Ldone:
    vzeroupper
    ret
