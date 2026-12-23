.code64
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # rsi = x (double *)
    # xmm0 = a (double)

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (largest multiple of 4 <= n)
    mov %rdi, %rax
    and $-4, %rax

    # rcx = element index i, start at 0
    xor %rcx, %rcx

    # Vector loop: process 4 doubles per iteration
    test %rax, %rax
    jz .Lscalar

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmulpd  %ymm1, %ymm0, %ymm1    # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)   # store back
    add     $4, %rcx               # i += 4
    cmp     %rax, %rcx
    jl      .Lvector

# Scalar cleanup for remaining 1-3 elements
.Lscalar:
    cmp %rdi, %rcx
    jge .Ldone

    vmovsd (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd %xmm1, %xmm0, %xmm1     # multiply by a (low lane of ymm0)
    vmovsd %xmm1, (%rsi,%rcx,8)    # store back
    inc %rcx
    jmp .Lscalar

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
