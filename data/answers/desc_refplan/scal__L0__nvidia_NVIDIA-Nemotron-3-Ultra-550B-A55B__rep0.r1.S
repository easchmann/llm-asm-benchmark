.section .text
.globl scal
.type scal, @function
scal:
    # %rdi = n (long)
    # %rsi = x (double*)
    # %xmm0 = a (double)

    # Broadcast scalar a to all 4 lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop bound: n & -4 (largest multiple of 4 <= n)
    mov %rdi, %rax
    and $-4, %rax

    # Element index i
    xor %rcx, %rcx

    # Vector loop: process 4 doubles per iteration
    test %rax, %rax
    jz .Lscalar
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1          # load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1            # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)          # store back
    add $4, %rcx
    cmp %rax, %rcx
    jne .Lvector

# Scalar loop: handle remaining 0-3 elements
.Lscalar:
    cmp %rdi, %rcx
    jge .Ldone
.Lscalar_loop:
    vmulsd (%rsi,%rcx,8), %xmm0, %xmm1    # x[i] * a (low lane of %xmm0 holds a)
    vmovsd %xmm1, (%rsi,%rcx,8)           # store result
    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
