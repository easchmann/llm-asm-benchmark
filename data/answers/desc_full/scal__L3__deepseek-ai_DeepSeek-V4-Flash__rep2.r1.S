.globl scal
scal:
    # System V: rdi = n, xmm0 = a, rsi = x

    # Check for small n (n < 4)
    cmp $4, %rdi
    jl .Lscalar_loop

    # Vectorized path for n >= 4
    # Broadcast a into all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    xor %rax, %rax           # i = 0
.Lvector_loop:
    # Check if we can process 4 more elements
    lea 4(%rax), %rcx
    cmp %rcx, %rdi
    jl .Lvector_done

    vmovupd (%rsi,%rax,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rax,8)
    add $4, %rax
    jmp .Lvector_loop

.Lvector_done:
    # Remaining elements (0-3)
    cmp %rax, %rdi
    je .Ldone
    jmp .Lscalar_tail

.Lscalar_loop:
    # n < 4, scalar path
    xor %rax, %rax

.Lscalar_tail:
    cmp %rax, %rdi
    je .Ldone
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    inc %rax
    jmp .Lscalar_tail

.Ldone:
    vzeroupper
    ret
