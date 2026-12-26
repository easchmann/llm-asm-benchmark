        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        /* System V AMD64:
           rdi = n, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
           xmm0 = alpha, xmm1 = beta                               */

        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 : vector part limit */
        xorq    %r10, %r10              /* r10 = i (row index)              */

.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2     /* A-row accumulator               */
        vxorpd  %ymm3, %ymm3, %ymm3     /* B-row accumulator               */
        xorq    %r11, %r11              /* r11 = j (column index)          */

        cmpq    %rax, %r11
        jge     .Lvec_done

        /* ---- vector part: j = 0 .. (n & ~3) - 1, step 4 ---- */
.Lvec_loop:
        vmovupd (%r8,%r11,8), %ymm4     /* x[j..j+3]                       */
        vmovupd (%rsi,%r11,8), %ymm5    /* A[i][j..j+3]                    */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd (%rdx,%r11,8), %ymm5    /* B[i][j..j+3]                    */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec_loop

.Lvec_done:
        /* ---- horizontal reduction: ymm2 -> xmm2, ymm3 -> xmm3 ---- */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        /* ---- scalar tail: j = (n & ~3) .. n-1 ---- */
        cmpq    %rdi, %r11
        jge     .Lscalar_done
.Lscalar_loop:
        vmovsd  (%rsi,%r11,8), %xmm4    /* A[i][j]                         */
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  (%rdx,%r11,8), %xmm5    /* B[i][j]                         */
        vmulsd  (%r8,%r11,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lscalar_loop
.Lscalar_done:

        /* ---- finish the row ---- */
        vmovsd  %xmm2, (%rcx)           /* tmp[i] = sum_A                  */
        vmulsd  %xmm0, %xmm2, %xmm4     /* alpha * sum_A                   */
        vmulsd  %xmm1, %xmm3, %xmm5     /* beta  * sum_B                   */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9)            /* y[i] = alpha*tmp[i] + beta*y[i] */

        addq    $8, %rcx                /* next tmp[i]                     */
        addq    $8, %r9                 /* next y[i]                       */
        leaq    (%rsi,%rdi,8), %rsi     /* next row of A                   */
        leaq    (%rdx,%rdi,8), %rdx     /* next row of B                   */
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow_loop

        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
