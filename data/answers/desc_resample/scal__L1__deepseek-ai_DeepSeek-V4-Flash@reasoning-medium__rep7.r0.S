# scal: scale an array of doubles by a constant a.
# void scal(long n, double a, double *x)
# n in rdi, a in xmm0, x in rsi
# Return value: none

    .text
    .globl scal
    .type scal, @function

scal:
    testq   %rdi, %rdi          # if n == 0, return
    jz      .Lend

    vbroadcastsd %xmm0, %ymm1   # ymm1 = {a, a, a, a}

    cmpq    $4, %rdi            # if n < 4, go to scalar loop
    jl      .Lscalar

.Lvector:
    vmovupd (%rsi), %ymm2       # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2 # multiply by a
    vmovupd %ymm2, (%rsi)       # store result
    addq    $32, %rsi           # advance pointer by 4 doubles
    subq    $4, %rdi            # decrement n
    cmpq    $4, %rdi
    jge     .Lvector

.Lscalar:
    testq   %rdi, %rdi
    jz      .Lend

.Lscalar_loop:
    movsd   (%rsi), %xmm2       # load one double
    mulsd   %xmm0, %xmm2        # multiply by a
    movsd   %xmm2, (%rsi)       # store result
    addq    $8, %rsi            # advance pointer by one double
    decq    %rdi
    jnz     .Lscalar_loop

.Lend:
    vzeroupper                  # clear upper YMM state
    ret

    .size scal, .-scal
