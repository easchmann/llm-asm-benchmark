.section .text
.globl fft
.type fft, @function

fft:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V AMD64 ABI):
       rdi = n (long)
       rsi = tw (const double*)
       rdx = x (const double*)
       rcx = y (double*) */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = tw */
    movq    %rdx, %rsi          /* rsi = x (reuse) */
    movq    %rcx, %r14          /* r14 = y */

    /* Special case n == 1 */
    cmpq    $1, %r12
    jne     .L_n_gt_1
    movupd  (%rsi), %xmm0       /* load x[0], x[1] */
    movupd  %xmm0, (%r14)       /* store to y[0], y[1] */
    jmp     .L_end

.L_n_gt_1:
    /* Compute log2(n) */
    bsrq    %r12, %r15          /* r15 = log2(n) */

    /* Bit-reversal permutation: copy x -> y in bit-reversed order */
    xorq    %rax, %rax          /* j = 0 */
.L_bitrev_loop:
    /* Compute rev = bit_reverse(rax, r15) */
    movq    %rax, %rcx          /* temp = j */
    xorq    %rdi, %rdi          /* rev = 0 */
    movq    %r15, %rdx          /* bit count */
.L_bitrev_inner:
    shlq    $1, %rdi            /* rev <<= 1 */
    movq    %rcx, %r8
    andq    $1, %r8             /* j & 1 */
    orq     %r8, %rdi           /* rev |= (j & 1) */
    shrq    $1, %rcx            /* j >>= 1 */
    decq    %rdx
    jnz     .L_bitrev_inner

    /* Load complex x[2*j] (16 bytes per complex) */
    movupd  (%rsi,%rax,16), %xmm0
    /* Store to y[2*rev] */
    movupd  %xmm0, (%r14,%rdi,16)

    incq    %rax
    cmpq    %r12, %rax
    jne     .L_bitrev_loop

    /* FFT stages (decimation-in-time, in-place on y) */
    movq    $1, %rax            /* stage = 1 */
.L_stage_loop:
    /* half_size = 1 << (stage-1) */
    movq    $1, %rbx
    movq    %rax, %rcx
    decq    %rcx
    shlq    %cl, %rbx           /* rbx = half_size */

    /* stride = n >> stage */
    movq    %r12, %rcx
    shrq    %cl, %rcx           /* rcx = stride */

    /* Group loop */
    xorq    %rdx, %rdx          /* group_start = 0 */
.L_group_loop:
    /* Butterfly loop */
    xorq    %rsi, %rsi          /* k = 0 */
.L_k_loop:
        /* index_a = group_start + k */
        leaq    (%rdx,%rsi), %rdi
        /* index_b = index_a + half_size */
        leaq    (%rdi,%rbx), %r8
        /* twiddle_index = k * stride */
        movq    %rsi, %r9
        imulq   %rcx, %r9       /* r9 = twiddle_index */

        /* Load a = y[2*index_a] */
        movupd  (%r14,%rdi,16), %xmm0
        /* Load b = y[2*index_b] */
        movupd  (%r14,%r8,16), %xmm1
        /* Load w = tw[2*twiddle_index] */
        leaq    (%r13,%r9,16), %r11
        movupd  (%r11), %xmm2

        /* Complex multiply: temp = b * w (result in %xmm3) */
        movapd  %xmm1, %xmm3
        movapd  %xmm2, %xmm4
        mulpd   %xmm4, %xmm3            /* xmm3 = (br*wr, bi*wi) */
        movapd  %xmm1, %xmm5
        shufpd  $1, %xmm5, %xmm5        /* xmm5 = (bi, br) */
        movapd  %xmm2, %xmm6
        shufpd  $1, %xmm6, %xmm6        /* xmm6 = (wi, wr) */
        mulpd   %xmm6, %xmm5            /* xmm5 = (bi*wi, br*wr) */
        subpd   %xmm5, %xmm3            /* xmm3 = (re, -re) */

        movapd  %xmm1, %xmm5
        shufpd  $1, %xmm5, %xmm5        /* xmm5 = (bi, br) */
        mulpd   %xmm2, %xmm5            /* xmm5 = (bi*wr, br*wi) */
        movapd  %xmm5, %xmm6
        shufpd  $1, %xmm6, %xmm6        /* xmm6 = (br*wi, bi*wr) */
        addpd   %xmm6, %xmm5            /* xmm5 = (im, im) */

        shufpd  $0, %xmm3, %xmm3        /* xmm3 = (re, re) */
        unpcklpd %xmm5, %xmm3           /* xmm3 = (re, im) */

        /* Butterfly: a' = a + temp, b' = a - temp */
        movapd  %xmm0, %xmm4
        addpd   %xmm3, %xmm4            /* a' */
        subpd   %xmm3, %xmm0            /* b' */

        /* Store results */
        movupd  %xmm4, (%r14,%rdi,16)
        movupd  %xmm0, (%r14,%r8,16)

        incq    %rsi
        cmpq    %rbx, %rsi
        jne     .L_k_loop

    /* Next group: group_start += 2 * half_size */
    leaq    (%rdx,%rbx,2), %rdx
    cmpq    %r12, %rdx
    jne     .L_group_loop

    /* Next stage */
    incq    %rax
    cmpq    %r15, %rax
    jne     .L_stage_loop

.L_end:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
