.text
.globl scal
.type scal, @function
scal:
    /* rdi = n, rsi = x, xmm0 = a */
    mov     %rdi, %rax            # copy n
    and     $-4, %rax             # rax = n & -4 (end of vector part)
    xor     %rcx, %rcx            # rcx = i = 0

    vbroadcastsd %xmm0, %ymm0     # broadcast a to all four lanes of ymm0

    /* Vector loop: process 4 doubles per iteration */
.Lvec_loop:
    cmp     %rax, %rcx
    jge     .Lscalar_loop

    vmovupd (%rsi,%rcx,8), %ymm1  # load 4 doubles from x[i]
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = ymm1 * a
    vmovupd %ymm1, (%rsi,%rcx,8)  # store back
    add     $4, %rcx              # i += 4
    jmp     .Lvec_loop

/* Scalar loop: process remaining 1-3 elements */
.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Lend

    vmovsd  (%rsi,%rcx,8), %xmm1  # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1   # xmm1 = xmm1 * a (low lane of xmm0 is a)
    vmovsd  %xmm1, (%rsi,%rcx,8)  # store back
    inc     %rcx                  # i += 1
    jmp     .Lscalar_loop

.Lend:
    vzeroupper                    # clear upper ymm state
    ret

.size scal, .-scal
