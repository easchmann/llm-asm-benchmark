.section .text
.globl fft
.type fft, @function

fft:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = n (long)
       rsi = tw (const double*)
       rdx = x (const double*)
       rcx = y (double*)
       Move to callee-saved registers for preservation across loops. */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* tw */
    movq    %rcx, %r14        /* y */
    movq    %rdx, %r15        /* x */

    /* Bit-reversal permutation: copy x -> y in bit-reversed order.
       n is in r12. We use incremental bit-reversal algorithm. */
    movq    %r12, %r10
    shrq    $1, %r10          /* r10 = n/2 (mask) */
    xorq    %r8, %r8          /* i = 0 */
    xorq    %r9, %r9          /* rev = 0 */

.bitrev_loop:
    cmpq    %r12, %r8
    jge     .bitrev_done

    /* Convert complex indices i and rev to double indices (multiply by 2) */
    movq    %r8, %rax
    addq    %rax, %rax        /* rax = i*2 */
    movq    %r9, %rbx
    addq    %rbx, %rbx        /* rbx = rev*2 */

    /* Load complex number from x and store to y */
    movupd  (%r15,%rax,8), %xmm0
    movupd  %xmm0, (%r14,%rbx,8)

    /* Compute next rev */
    movq    %r10, %r11        /* mask = n/2 */
.bitrev_while:
    testq   %r11, %r9
    jz      .bitrev_while_done
    xorq    %r11, %r9
    shrq    $1, %r11
    jmp     .bitrev_while
.bitrev_while_done:
    xorq    %r11, %r9

    incq    %r8
    jmp     .bitrev_loop

.bitrev_done:

    /* Iterative FFT stages (radix-2 decimation-in-time).
       len = 2, 4, 8, ..., n
       half = len/2
       step = n/len  (twiddle factor stride in complex numbers) */
    movq    $2, %r8           /* len = 2 */
    movq    %r12, %r10
    shrq    $1, %r10          /* step = n/2 */

.stage_loop:
    cmpq    %r12, %r8
    jg      .fft_done

    movq    %r8, %r9
    shrq    $1, %r9           /* half = len/2 */
    xorq    %r11, %r11        /* i = 0 */

.i_loop:
    cmpq    %r12, %r11
    jge     .i_loop_done

    xorq    %rdx, %rdx        /* j = 0 */

.j_loop:
    cmpq    %r9, %rdx
    jge     .j_loop_done

    /* Compute complex indices:
       u_idx = i + j
       v_idx = i + j + half
       tw_idx = j * step */
    leaq    (%r11,%rdx), %rax         /* i+j */
    leaq    (%rax,%r9), %rbx          /* i+j+half */
    movq    %rdx, %rcx
    imulq   %r10, %rcx                /* j*step */

    /* Convert to double indices (multiply by 2) for memory addressing */
    addq    %rax, %rax
    addq    %rbx, %rbx
    addq    %rcx, %rcx

    /* Load u = y[u_idx], v = y[v_idx], w = tw[tw_idx] */
    movupd  (%r14,%rax,8), %xmm0      /* u */
    movupd  (%r14,%rbx,8), %xmm1      /* v */
    movupd  (%r13,%rcx,8), %xmm2      /* w */

    /* Complex multiply v * w -> xmm4.
       xmm1 = v (v_re, v_im), xmm2 = w (w_re, w_im) */
    movapd  %xmm2, %xmm3
    shufpd  $1, %xmm2, %xmm3          /* xmm3 = (w_im, w_re) */
    movapd  %xmm1, %xmm4
    mulpd   %xmm2, %xmm4              /* xmm4 = (v_re*w_re, v_im*w_im) */
    mulpd   %xmm3, %xmm1              /* xmm1 = (v_re*w_im, v_im*w_re) */

    /* xmm4 = (re_prod, im_prod), xmm1 = (re_swap, im_swap) */
    movapd  %xmm4, %xmm3
    shufpd  $1, %xmm4, %xmm3          /* xmm3 = (im_prod, re_prod) */
    subpd   %xmm3, %xmm4              /* xmm4 = (re_prod - im_prod, im_prod - re_prod) */
    movapd  %xmm1, %xmm3
    shufpd  $1, %xmm1, %xmm3          /* xmm3 = (im_swap, re_swap) */
    addpd   %xmm3, %xmm1              /* xmm1 = (re_swap+im_swap, re_swap+im_swap) */
    unpcklpd %xmm1, %xmm4             /* xmm4 = (real, imag) = v*w */

    /* Butterfly:
       u + v*w -> y[u_idx]
       u - v*w -> y[v_idx] */
    movapd  %xmm0, %xmm5
    addpd   %xmm4, %xmm5              /* u + v*w */
    subpd   %xmm4, %xmm0              /* u - v*w */

    movupd  %xmm5, (%r14,%rax,8)
    movupd  %xmm0, (%r14,%rbx,8)

    incq    %rdx
    jmp     .j_loop

.j_loop_done:
    addq    %r8, %r11                 /* i += len */
    jmp     .i_loop

.i_loop_done:
    salq    $1, %r8                   /* len *= 2 */
    shrq    $1, %r10                  /* step /= 2 */
    jmp     .stage_loop

.fft_done:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
