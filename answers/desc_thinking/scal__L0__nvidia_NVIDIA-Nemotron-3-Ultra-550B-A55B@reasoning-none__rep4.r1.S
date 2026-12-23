.text
.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# RDI = n, XMM1 = a, RDX = x

scal:
    vmovsd  %xmm1, %xmm0          # xmm0 = a (broadcast source)
    vbroadcastsd %xmm0, %ymm0     # ymm0 = {a, a, a, a}

    testq   %rdi, %rdi
    jle     .Lend                 # n <= 0 (should not happen per spec, but safe)

    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (vector loop count)
    je      .Lscalar              # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rdx), %ymm1         # load 4 doubles from x
    vmulpd  %ymm0, %ymm1, %ymm1   # multiply by a
    vmovupd %ymm1, (%rdx)         # store back to x
    addq    $32, %rdx             # advance pointer by 4 * 8 = 32 bytes
    decq    %rcx
    jne     .Lvector_loop

.Lscalar:
    andq    $3, %rdi              # rdi = n % 4
    je      .Lend

.Lscalar_loop:
    vmovsd  (%rdx), %xmm1         # load one double
    vmulsd  %xmm0, %xmm1, %xmm1   # multiply by a (xmm0 holds scalar a)
    vmovsd  %xmm1, (%rdx)         # store back
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Lend:
    vzeroupper                    # clean upper YMM state for legacy SSE callers
    ret

.size scal, .-scal
