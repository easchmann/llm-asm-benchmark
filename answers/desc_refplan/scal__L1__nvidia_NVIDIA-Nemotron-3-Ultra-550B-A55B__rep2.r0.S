.text
.globl scal
.type scal, @function
scal:
    # Broadcast scalar 'a' (in xmm0) to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute end index for vector loop: n & -4 (round down to multiple of 4)
    mov %rdi, %rax
    and $~3, %rax

    # Vector loop: process 4 doubles per iteration
    xor %rcx, %rcx                # i = 0
.Lvec_loop:
    cmp %rax, %rcx
    jge .Lscalar_loop             # if i >= vector_limit, exit vector loop

    vmovupd (%rsi, %rcx, 8), %ymm1    # load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1        # multiply by a
    vmovupd %ymm1, (%rsi, %rcx, 8)    # store back

    add $4, %rcx
    jmp .Lvec_loop

# Scalar loop: process remaining 0-3 elements
.Lscalar_loop:
    cmp %rdi, %rcx
    jge .Lend                     # if i >= n, done

    vmovsd (%rsi, %rcx, 8), %xmm1     # load x[i]
    vmulsd %xmm0, %xmm1, %xmm1        # multiply by a (low lane of xmm0/ymm0)
    vmovsd %xmm1, (%rsi, %rcx, 8)     # store back

    inc %rcx
    jmp .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
