.text
.globl scal
.type scal, @function
.align 16
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    vbroadcastsd ymm0, xmm0        # broadcast a to all 4 lanes of ymm0
    vbroadcastsd xmm1, xmm0        # broadcast a to both lanes of xmm1

    test    rdi, rdi
    jle     .Lend                  # n >= 1 per spec, but guard anyway

    # Vectorized loop: process 4 doubles per iteration
    mov     rax, rdi
    shr     rax, 2                 # rax = n / 4
    test    rax, rax
    jz      .Lremainder

.Lvec_loop:
    vmovupd ymm2, [rsi]            # load 4 doubles (unaligned)
    vmulpd  ymm2, ymm2, ymm0       # multiply by a
    vmovupd [rsi], ymm2            # store back
    add     rsi, 32                # advance pointer by 4*8 = 32 bytes
    dec     rax
    jnz     .Lvec_loop

.Lremainder:
    and     rdi, 3                 # rdi = n % 4
    jz      .Lend

    cmp     rdi, 2
    jl      .Lone                  # 1 element left

    # Two elements left
    vmovupd xmm2, [rsi]
    vmulpd  xmm2, xmm2, xmm1
    vmovupd [rsi], xmm2
    add     rsi, 16
    sub     rdi, 2
    je      .Lend

.Lone:
    # One element left
    vmovsd  xmm2, [rsi]
    vmulsd  xmm2, xmm2, xmm0
    vmovsd  [rsi], xmm2

.Lend:
    vzeroupper                     # avoid AVX-SSE transition penalty
    ret

.size scal, .-scal
