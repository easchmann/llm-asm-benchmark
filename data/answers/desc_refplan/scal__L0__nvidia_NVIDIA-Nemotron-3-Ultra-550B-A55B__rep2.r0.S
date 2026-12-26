.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop limit: largest multiple of 4 <= n
    mov %rdi, %rax
    and $~3, %rax          # rax = n & -4

    xor %rcx, %rcx         # i = 0

    # Vector loop: process 4 doubles per iteration
.Lvec_loop:
    cmp %rax, %rcx
    jge .Lscalar_loop      # if i >= n_vec, exit vector loop

    vmovupd (%rsi,%rcx,8), %ymm1   # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = a * ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)   # store back

    add $4, %rcx
    jmp .Lvec_loop

# Scalar loop: handle remaining 1-3 elements
.Lscalar_loop:
    cmp %rdi, %rcx
    jge .Lend              # if i >= n, done

    vmovsd (%rsi,%rcx,8), %xmm1    # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1     # xmm1 = a * xmm1 (low lane)
    vmovsd %xmm1, (%rsi,%rcx,8)    # store back

    inc %rcx
    jmp .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
