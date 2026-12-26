    .text
    .globl fft
    .type fft, @function
fft:
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    pushq   %rbx

    /* Since n is a nonzero power of two, bsr(n) is exactly log2(n). */
    bsrq    %rdi, %r8              /* r8 = bits */

    /* Bit-reversed permutation: y[r] = x[i]. */
    xorl    %r9d, %r9d             /* r9 = i */
.Lfft_permute_loop:
    cmpq    %rdi, %r9
    jge     .Lfft_permute_done

    movq    %r9, %rax              /* rax = remaining bits of i */
    movq    %r8, %r11              /* r11 = number of bits left */
    xorl    %r10d, %r10d           /* r10 = r */
    testq   %r11, %r11
    jz      .Lfft_permute_copy

.Lfft_reverse_bits:
    shlq    $1, %r10
    shrq    $1, %rax               /* CF = next low bit of i */
    adcq    $0, %r10
    decq    %r11
    jnz     .Lfft_reverse_bits

.Lfft_permute_copy:
    movq    %r9, %rax
    shlq    $4, %rax               /* 16 bytes per complex number */
    movupd  (%rdx,%rax), %xmm0
    shlq    $4, %r10
    movupd  %xmm0, (%rcx,%r10)

    incq    %r9
    jmp     .Lfft_permute_loop

.Lfft_permute_done:
    movl    $2, %r8d               /* r8 = len */

.Lfft_stage_test:
    cmpq    %rdi, %r8
    jg      .Lfft_done

    movq    %r8, %r9
    shrq    $1, %r9                /* r9 = half = len / 2 */

    movq    %rdi, %rax
    xorl    %edx, %edx
    divq    %r8                    /* n and len are positive powers of two */
    movq    %rax, %r10             /* r10 = step = n / len */

    xorl    %r11d, %r11d           /* r11 = s */

.Lfft_s_loop:
    xorl    %edx, %edx             /* rdx = j */

.Lfft_j_loop:
    /* Load tw[j * step]. */
    movq    %rdx, %rax
    imulq   %r10, %rax
    shlq    $4, %rax
    movsd   (%rsi,%rax), %xmm0     /* xmm0 = wr */
    movsd   8(%rsi,%rax), %xmm1    /* xmm1 = wi */

    /* rbx = a, and rax = byte offset from a to b. */
    leaq    (%r11,%rdx), %rax
    shlq    $4, %rax
    leaq    (%rcx,%rax), %rbx
    movq    %r9, %rax
    shlq    $4, %rax

    movsd   (%rbx,%rax), %xmm2     /* xmm2 = b real */
    movsd   8(%rbx,%rax), %xmm3    /* xmm3 = b imaginary */

    /* xmm4 = tr = wr * br - wi * bi. */
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    movapd  %xmm1, %xmm5
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm4

    /* xmm5 = ti = wr * bi + wi * br. */
    movapd  %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm5

    /* Load a and perform the two output updates. */
    movsd   (%rbx), %xmm2          /* xmm2 = a real */
    movsd   8(%rbx), %xmm3         /* xmm3 = a imaginary */

    movapd  %xmm2, %xmm6
    subsd   %xmm4, %xmm6
    movsd   %xmm6, (%rbx,%rax)

    movapd  %xmm3, %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm6, 8(%rbx,%rax)

    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm3
    movsd   %xmm2, (%rbx)
    movsd   %xmm3, 8(%rbx)

    incq    %rdx
    cmpq    %r9, %rdx
    jl      .Lfft_j_loop

    addq    %r8, %r11
    cmpq    %rdi, %r11
    jl      .Lfft_s_loop

    addq    %r8, %r8               /* len *= 2 */
    jmp     .Lfft_stage_test

.Lfft_done:
    popq    %rbx
    ret
    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
