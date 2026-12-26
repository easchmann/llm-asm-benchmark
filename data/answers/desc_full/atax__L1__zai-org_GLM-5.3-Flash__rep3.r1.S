# void atax(long m, long n, const double *A, const double *x,
#            double *y, double *tmp)
#
# tmp[i] = sum_j A[i][j] * x[j]
# y[j]  += A[i][j] * tmp[i]   for every row i
#
# System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
# Uses AVX/AVX2, no AVX-512, no calls. GNU as, AT&T syntax.

    .text
    .globl  atax
    .type   atax, @function
atax:
    vpxor   %xmm0, %xmm0, %xmm0     # zero vector (upper ymm lanes cleared too)

    # ---- zero y[0..n-1] ----------------------------------------------
    movq    %rsi, %rax              # rax = n
    movq    %r8, %r10               # r10 = y scan pointer
.Lzero4:
    cmpq    $4, %rax
    jl      .Lzero_rem
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    subq    $4, %rax
    jmp     .Lzero4
.Lzero_rem:
    testq   %rax, %rax
    jz      .Lzero_done
.Lzero_rl:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lzero_rl
.Lzero_done:

    # ---- main loop over rows i ---------------------------------------
    # rdx = current row start (A + i*n), rsi = n, rcx = x, r8 = y, r9 = tmp
.Lrow_loop:
    # tmp[i] = dot(row_i, x)
    vpxor   %ymm1, %ymm1, %ymm1     # vector accumulator
    vpxor   %xmm4, %xmm4, %xmm4     # scalar accumulator for remainder
    movq    %rdx, %rax              # rax = row scan pointer
    movq    %rcx, %r10              # r10 = x scan pointer
    movq    %rsi, %r11              # r11 = j counter
.Ldot4:
    cmpq    $4, %r11
    jl      .Ldot_rem
    vmovupd (%rax), %ymm0
    vmulpd  (%r10), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq    $32, %rax
    addq    $32, %r10
    subq    $4, %r11
    jmp     .Ldot4
.Ldot_rem:
    testq   %r11, %r11
    jz      .Ldot_done
.Ldot_rl:
    vmovsd  (%rax), %xmm0
    vmulsd  (%r10), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    addq    $8, %rax
    addq    $8, %r10
    decq    %r11
    jnz     .Ldot_rl
.Ldot_done:
    vextractf128 $1, %ymm1, %xmm0  # high two partial sums
    vaddpd  %xmm1, %xmm0, %xmm0    # add low two
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal total in lane 0
    vaddsd  %xmm4, %xmm0, %xmm0    # add remainder part
    vmovsd  %xmm0, (%r9)           # store tmp[i]
    addq    $8, %r9
    vbroadcastsd %xmm0, %ymm2      # ymm2 = tmp[i] in every lane

    # y[j] += A[i][j] * tmp[i]
    movq    %rdx, %rax              # rax = row start again
    movq    %r8, %r10               # r10 = y scan pointer
    movq    %rsi, %r11              # r11 = j counter
.Ly4:
    cmpq    $4, %r11
    jl      .Ly_rem
    vmovupd (%rax), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  (%r10), %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %rax
    addq    $32, %r10
    subq    $4, %r11
    jmp     .Ly4
.Ly_rem:
    testq   %r11, %r11
    jz      .Ly_done
.Ly_rl:
    vmovsd  (%rax), %xmm0          # A[i][j]
    vmulsd  %xmm2, %xmm0, %xmm0    # * tmp[i] (low lane of ymm2)
    vaddsd  (%r10), %xmm0, %xmm0   # + y[j]
    vmovsd  %xmm0, (%r10)          # -> y[j]
    addq    $8, %rax
    addq    $8, %r10
    decq    %r11
    jnz     .Ly_rl
.Ly_done:
    leaq    (%rdx,%rsi,8), %rdx    # advance to next row (n doubles)
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret
    .size   atax, .-atax
