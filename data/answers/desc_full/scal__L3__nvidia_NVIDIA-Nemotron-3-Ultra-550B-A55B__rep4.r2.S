.text
.globl scal
.type scal, @function
.align 16
scal:
    # %rdi = n (long)
    # %xmm0 = a (double)
    # %rsi = x (double*)

    vbroadcastsd %xmm0, %ymm0        # broadcast a to all 4 lanes of ymm0 (also sets xmm0 to two copies of a)

    test %rdi, %rdi
    jle .Lend                        # n >= 1 per spec, but guard anyway

    # Vectorized loop: process 4 doubles per iteration
    mov %rdi, %rax
    shr $2, %rax                     # %rax = n / 4
    test %rax, %rax
    jz .Lremainder

.Lvec_loop:
    vmovupd (%rsi), %ymm2            # load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm2, %ymm2       # multiply by a
    vmovupd %ymm2, (%rsi)            # store back
    add $32, %rsi                    # advance pointer by 4*8 = 32 bytes
    dec %rax
    jnz .Lvec_loop

.Lremainder:
    and $3, %rdi                     # %rdi = n % 4
    jz .Lend

    cmp $2, %rdi
    jl .Lone                         # 1 element left

    # Two elements left
    vmovupd (%rsi), %xmm2
    vmulpd %xmm0, %xmm2, %xmm2       # xmm0 holds two copies of a
    vmovupd %xmm2, (%rsi)
    add $16, %rsi
    sub $2, %rdi
    je .Lend

.Lone:
    # One element left
    vmovsd (%rsi), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2       # low 64 bits of xmm0 is a
    vmovsd %xmm2, (%rsi)

.Lend:
    vzeroupper                       # avoid AVX-SSE transition penalty
    ret

.size scal, .-scal
