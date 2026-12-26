.text
.globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    test %rdi, %rdi
    jle .Lret

    # Save scalar a in xmm2 (used in scalar tail)
    movsd %xmm0, %xmm2
    # Broadcast a to ymm1 for vector multiplication
    vbroadcastsd %xmm0, %ymm1

    xor %edx, %edx          # i = 0 (index in units of doubles)

    # Vector loop: process 4 doubles at a time
.Lvec:
    cmp $4, %rdi
    jl .Lscalar_start
    vmovupd (%rsi,%rdx,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)
    add $4, %rdx
    sub $4, %rdi
    jmp .Lvec

.Lscalar_start:
    # Process remaining elements one by one
    test %rdi, %rdi
    jle .Lret
.Lscalar:
    movsd (%rsi,%rdx,8), %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rsi,%rdx,8)
    inc %rdx
    dec %rdi
    jnz .Lscalar

.Lret:
    ret
