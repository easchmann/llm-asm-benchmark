    .text
    .globl fft
    .type fft, @function

fft:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r8          /* r8  = n   */
    movq    %rsi, %r9          /* r9  = tw  */
    movq    %rdx, %r12         /* r12 = x   */
    movq    %rcx, %r13         /* r13 = y   */

    bsfq    %r8, %r14          /* r14 = log2(n) (n is a power of two) */

    /* ---------------- Phase 1: bit-reversal copy x -> y ---------------- */
    xorq    %rax, %rax         /* rax = j */
.Lbrev_loop:
    cmpq    %r8, %rax
    jge     .Lbrev_done

    movq    %rax, %rdx         /* tmp = j   */
    xorq    %rcx, %rcx         /* rev = 0   */
    movq    %r14, %rsi         /* counter = nbits */
.Lrev_inner:
    testq   %rsi, %rsi
    jz      .Lrev_inner_done
    btq     $0, %rdx           /* CF = tmp & 1 */
    adcq    %rcx, %rcx         /* rev = rev*2 + CF */
    shrq    $1, %rdx           /* tmp >>= 1 */
    decq    %rsi
    jmp     .Lrev_inner
.Lrev_inner_done:

    movq    %rax, %r10
    shlq    $4, %r10           /* byte offset of x[j] */
    movdqu  (%r12,%r10), %xmm0
    movq    %rcx, %r11
    shlq    $4, %r11           /* byte offset of y[rev] */
    movdqu  %xmm0, (%r13,%r11)

    incq    %rax
    jmp     .Lbrev_loop
.Lbrev_done:

    /* ---------------- Phase 2: iterative butterflies ---------------- */
    movq    $2, %r10           /* s = 2 */
    movq    $1, %rcx           /* half = 1 */
    movq    %r8, %rdx          /* stride = n */
    shrq    $1, %rdx           /* stride = n/2 */

.Lstage_loop:
    cmpq    %r8, %r10
    jg      .Lstage_done

    xorq    %rax, %rax         /* base = 0 */
.Lbase_loop:
    cmpq    %r8, %rax
    jge     .Lbase_done

    xorq    %rsi, %rsi         /* k = 0 */
.Lk_loop:
    cmpq    %rcx, %rsi
    jge     .Lk_done

    /* idx = k * stride ; load tw[idx] */
    movq    %rsi, %rdi
    imulq   %rdx, %rdi
    shlq    $4, %rdi
    addq    %r9, %rdi
    movsd   (%rdi), %xmm0       /* wr */
    movsd   8(%rdi), %xmm1      /* wi */

    /* addr_a = y + (base+k)*16 */
    movq    %rax, %rdi
    addq    %rsi, %rdi
    shlq    $4, %rdi
    addq    %r13, %rdi

    /* addr_b = addr_a + half*16 */
    movq    %rcx, %r11
    shlq    $4, %r11
    addq    %rdi, %r11

    movsd   (%rdi), %xmm2       /* ar */
    movsd   8(%rdi), %xmm3      /* ai */
    movsd   (%r11), %xmm4       /* br */
    movsd   8(%r11), %xmm5      /* bi */

    /* tr = br*wr - bi*wi */
    movapd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6        /* xmm6 = tr */

    /* ti = br*wi + bi*wr */
    movapd  %xmm4, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   %xmm0, %xmm8
    addsd   %xmm8, %xmm7        /* xmm7 = ti */

    movapd  %xmm2, %xmm8
    addsd   %xmm6, %xmm2        /* xmm2 = ar+tr */
    subsd   %xmm6, %xmm8        /* xmm8 = ar-tr */

    movapd  %xmm3, %xmm9
    addsd   %xmm7, %xmm3        /* xmm3 = ai+ti */
    subsd   %xmm7, %xmm9        /* xmm9 = ai-ti */

    movsd   %xmm2, (%rdi)
    movsd   %xmm3, 8(%rdi)
    movsd   %xmm8, (%r11)
    movsd   %xmm9, 8(%r11)

    incq    %rsi
    jmp     .Lk_loop
.Lk_done:

    addq    %r10, %rax         /* base += s */
    jmp     .Lbase_loop
.Lbase_done:

    shlq    $1, %r10           /* s *= 2 */
    shlq    $1, %rcx           /* half *= 2 */
    shrq    $1, %rdx           /* stride /= 2 */
    jmp     .Lstage_loop
.Lstage_done:

    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size fft, .-fft
