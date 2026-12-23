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
    movq    %rdi, %r12          /* r12 = n (complex count) */
    movq    %rsi, %r13          /* r13 = tw */
    movq    %rdx, %rsi          /* rsi = x */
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

    /* n_double = 2*n */
    movq    %r12, %r10
    shlq    $1, %r10            /* r10 = n_double */

    /* Bit-reversal permutation: copy x -> y in bit-reversed order */
    xorq    %rbx, %rbx          /* j_complex = 0 */
    xorq    %rax, %rax          /* j_double = 0 */
.L_bitrev_loop:
    /* Compute rev_complex = bit_reverse(j_complex, log2n) */
    movq    %rbx, %rcx          /* temp = j_complex */
    xorq    %rdi, %rdi          /* rev_complex = 0 */
    movq    %r15, %rdx          /* bit count */
.L_bitrev_inner:
    shlq    $1, %rdi            /* rev <<= 1 */
    movq    %rcx, %r8
    andq    $1, %r8             /* j & 1 */
    orq     %r8, %rdi           /* rev |= (j & 1) */
    shrq    $1, %rcx            /* j >>= 1 */
    decq    %rdx
    jnz     .L_bitrev_inner

    /* rev_double = rev_complex * 2 */
    shlq    $1, %rdi

    /* Load complex x[j_double] (16 bytes = two doubles) */
    movupd  (%rsi,%rax,8), %xmm0
    /* Store to y[rev_double] */
    movupd  %xmm0, (%r14,%rdi,8)

    incq    %rbx
    addq    $2, %rax
    cmpq    %r12, %rbx
    jne     .L_bitrev_loop

    /* FFT stages (decimation-in-time, in-place on y) */
    movq    $1, %rax            /* stage = 1 */
    movq    $2, %rbx            /* half_size_double = 2 */
.L_stage_loop:
    /* stride_double = n_double >> stage */
    movq    %r10, %rcx          /* rcx = n_double */
    movb    %al, %cl            /* cl = stage */
    shrq    %cl, %rcx           /* rcx = stride_double */

    /* Group loop */
    xorq    %rdx, %rdx          /* group_start_double = 0 */
.L_group_loop:
    /* Butterfly loop */
    xorq    %rsi, %rsi          /* k_double = 0 */
    xorq    %r9, %r9            /* twiddle_double = 0 */
.L_k_loop:
        /* index_a_double = group_start_double + k_double */
        leaq    (%rdx,%rsi), %rdi
        /* index_b_double = index_a_double + half_size_double */
        leaq    (%rdi,%rbx), %r8

        /* Load a = y[index_a_double] */
        movupd  (%r14,%rdi,8), %xmm0
        /* Load b = y[index_b_double] */
        movupd  (%r14,%r8,8), %xmm1
        /* Load w = tw[twiddle_double] */
        leaq    (%r13,%r9,8), %r11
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
        movupd  %xmm4, (%r14,%rdi,8)
        movupd  %xmm0, (%r14,%r8,8)

        /* Next k */
        addq    $2, %rsi
        addq    %rcx, %r9
        cmpq    %rbx, %rsi
        jne     .L_k_loop

    /* Next group: group_start_double += 2 * half_size_double */
    leaq    (%rdx,%rbx,2), %rdx
    cmpq    %r10, %rdx
    jne     .L_group_loop

    /* Next stage */
    incq    %rax
    addq    %rbx, %rbx          /* half_size_double *= 2 */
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
