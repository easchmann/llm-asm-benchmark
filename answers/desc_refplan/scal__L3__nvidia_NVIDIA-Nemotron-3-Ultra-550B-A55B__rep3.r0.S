.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # rsi = x (double *)
    # xmm0 = a (double)

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # rax = n & -4  (largest multiple of 4 <= n)
    mov rax, rdi
    and rax, -4

    # rcx = element index i, start at 0
    xor rcx, rcx

    # Vector loop: process 4 doubles per iteration
    test rax, rax
    jz .Lscalar

.Lvector:
    vmovupd ymm1, (%rsi,%rcx,8)   # load x[i..i+3]
    vmulpd  ymm1, ymm1, ymm0      # multiply by a
    vmovupd (%rsi,%rcx,8), ymm1   # store back
    add     $4, rcx               # i += 4
    cmp     rax, rcx
    jl      .Lvector

# Scalar cleanup for remaining 1-3 elements
.Lscalar:
    cmp rdi, rcx
    jge .Ldone

    vmovsd xmm1, (%rsi,%rcx,8)    # load x[i]
    vmulsd xmm1, xmm1, xmm0       # multiply by a (low lane of ymm0)
    vmovsd (%rsi,%rcx,8), xmm1    # store back
    inc rcx
    jmp .Lscalar

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
