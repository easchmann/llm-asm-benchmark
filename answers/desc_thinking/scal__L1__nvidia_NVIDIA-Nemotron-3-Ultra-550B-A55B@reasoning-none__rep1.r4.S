.text
.globl scal
.type scal, @function
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Lend

    /* Broadcast scalar a to all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* rcx = number of 4-double vectors (n / 4) */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lremainder_vec

    /* Unroll main loop by 4 vectors (16 doubles, 128 bytes) */
    movq    %rcx, %rax
    andq    $3, %rax         # rax = remaining vectors after unroll (0-3)
    shrq    $2, %rcx         # rcx = number of 4-vector iterations
    testq   %rcx, %rcx
    je      .Lvector_remainder

.Lvector_loop4:
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmovupd 64(%rsi), %ymm3
    vmovupd 96(%rsi), %ymm4
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm1, (%rsi)
    vmovupd %ymm2, 32(%rsi)
    vmovupd %ymm3, 64(%rsi)
    vmovupd %ymm4, 96(%rsi)
    addq    $128, %rsi
    decq    %rcx
    jne     .Lvector_loop4

.Lvector_remainder:
    testq   %rax, %rax
    je      .Lremainder_vec
.Lvector_rem_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jne     .Lvector_rem_loop

.Lremainder_vec:
    /* Process remaining 0-3 doubles with scalar code */
    movq    %rdi, %rcx
    andq    $3, %rcx         # rcx = n % 4
    testq   %rcx, %rcx
    je      .Lend

    /* Broadcast scalar a to xmm1 for scalar mulsd */
    vmovq   %xmm0, %xmm1
.Lscalar_loop:
    vmulsd  (%rsi), %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jne     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
