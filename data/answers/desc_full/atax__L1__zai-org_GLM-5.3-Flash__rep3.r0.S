# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
#
# tmp[i] = sum_j A[i][j] * x[j]
# y[j]  += A[i][j] * tmp[i]   for every row i
#
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
# Uses AVX/AVX2, no AVX-512, no calls.

    .text
    .globl  atax
    .type   atax, @function
atax:
    # ---- zero y[0..n-1] ----------------------------------------------
    vpxor   ymm0, ymm0, ymm0
    mov     r10, r8                 # r10 = y scan pointer
    mov     rax, rsi                # rax = n
.Lzero4:
    cmp     rax, 4
    jl      .Lzero_rem
    vmovupd [r10], ymm0
    add     r10, 32
    sub     rax, 4
    jmp     .Lzero4
.Lzero_rem:
    test    rax, rax
    jz      .Lzero_done
.Lzero_rl:
    vmovsd  [r10], xmm0
    add     r10, 8
    dec     rax
    jnz     .Lzero_rl
.Lzero_done:

    # ---- main loop over rows i ---------------------------------------
    # rdx = current row start (A + i*n), rsi = n, rcx = x, r8 = y, r9 = tmp
.Lrow_loop:
    # tmp[i] = dot(row_i, x)
    vpxor   ymm1, ymm1, ymm1        # vector accumulator
    vpxor   xmm4, xmm4, xmm4        # scalar accumulator for remainder
    mov     rax, rdx                # rax = row scan pointer
    mov     r10, rcx                # r10 = x scan pointer
    mov     r11, rsi                # r11 = j counter
.Ldot4:
    cmp     r11, 4
    jl      .Ldot_rem
    vmovupd ymm0, [rax]
    vmulpd  ymm0, ymm0, [r10]
    vaddpd  ymm1, ymm1, ymm0
    add     rax, 32
    add     r10, 32
    sub     r11, 4
    jmp     .Ldot4
.Ldot_rem:
    test    r11, r11
    jz      .Ldot_done
.Ldot_rl:
    vmovsd  xmm0, [rax]
    vmulsd  xmm0, xmm0, [r10]
    vaddsd  xmm4, xmm4, xmm0
    add     rax, 8
    add     r10, 8
    dec     r11
    jnz     .Ldot_rl
.Ldot_done:
    vextractf128 xmm0, ymm1, $1    # high two partial sums
    vaddpd  xmm0, xmm0, xmm1       # add low two
    vhaddpd xmm0, xmm0, xmm0       # horizontal total in lane 0
    vaddsd  xmm0, xmm0, xmm4       # add remainder part
    vmovsd  [r9], xmm0             # store tmp[i]
    add     r9, 8
    vbroadcastsd ymm2, xmm0        # ymm2 = tmp[i] in every lane

    # y[j] += A[i][j] * tmp[i]
    mov     rax, rdx                # rax = row start again
    mov     r10, r8                 # r10 = y scan pointer
    mov     r11, rsi                # r11 = j counter
.Ly4:
    cmp     r11, 4
    jl      .Ly_rem
    vmovupd ymm0, [rax]
    vmulpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, [r10]
    vmovupd [r10], ymm0
    add     rax, 32
    add     r10, 32
    sub     r11, 4
    jmp     .Ly4
.Ly_rem:
    test    r11, r11
    jz      .Ly_done
.Ly_rl:
    vmovsd  xmm0, [rax]            # A[i][j]
    vmulsd  xmm0, xmm0, xmm2       # * tmp[i] (low lane of ymm2)
    vaddsd  xmm0, xmm0, [r10]      # + y[j]
    vmovsd  [r10], xmm0            # -> y[j]
    add     rax, 8
    add     r10, 8
    dec     r11
    jnz     .Ly_rl
.Ly_done:
    lea     rdx, [rdx + rsi*8]      # advance to next row (n doubles)
    dec     rdi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size   atax, .-atax
