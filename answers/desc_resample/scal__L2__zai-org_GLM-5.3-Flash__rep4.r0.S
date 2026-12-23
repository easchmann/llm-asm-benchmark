# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
# System V AMD64: n in %rdi, a in low half of %xmm0, x in %rdx
# Uses AVX: processes 4 doubles per iteration with a YMM broadcast,
# leftovers with scalar double multiplies.

    .text
    .globl scal
scal:
    # %rdi = n (at least 1)
    # %rdx = x
    # %xmm0 = a

    vbroadcastsd %xmm0, %ymm0      # a replicated into 4 double lanes
    movq    %rdi, %rcx             # element counter

main_loop:
    cmpq    $4, %rcx               # while (count >= 4)
    jl      rem_loop
    vmovupd (%rdx), %ymm1          # load 4 doubles (may be unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1    # multiply by a
    vmovupd %ymm1, (%rdx)          # store back
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     main_loop

rem_loop:
    testq   %rcx, %rcx             # while (count > 0)
    jle     done
    vmovsd  (%rdx), %xmm1          # load one double (may be unaligned)
    vmulsd  %xmm0, %xmm1, %xmm1    # multiply by a
    vmovsd  %xmm1, (%rdx)          # store back
    addq    $8, %rdx
    decq    %rcx
    jmp     rem_loop

done:
    vzeroupper
    ret
    .size scal, .-scal
