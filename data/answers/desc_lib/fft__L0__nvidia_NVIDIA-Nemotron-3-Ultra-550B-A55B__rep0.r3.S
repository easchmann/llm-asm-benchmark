/* fft.S - x86-64 implementation of iterative FFT with bit-reversal permutation
 * Function signature: void fft(long n, const double *tw, const double *x, double *y)
 * Uses SSE2 for complex arithmetic. Compatible with GNU assembler (AT&T syntax).
 */

.section .text
.balign 16
.globl fft
.type fft, @function

fft:
    /* Save callee-saved registers and align stack to 16 bytes */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            /* 5 pushes = 40 bytes; -8 -> 48 bytes (16-byte aligned) */

    /* Register assignment at entry:
     *   %rdi = n
     *   %rsi = tw
     *   %rdx = x
     *   %rcx = y
     */

    /* ---------- Bit-reversal permutation ---------- */
    movq    %rdi, %rax
    bsrq    %rax, %r8             /* %r8 = bits = log2(n) */

    xorq    %r9, %r9              /* %r9 = i (complex index) */
    xorq    %r10, %r10            /* %r10 = 2*i (double index for x) */

bitrev_outer:
    cmpq    %rdi, %r9
    jge     bitrev_done

    movq    %r9, %rax             /* copy i */
    xorq    %r11, %r11            /* %r11 = r (reversed index) */
    movq    %r8, %rbx             /* %rbx = bit counter */

bitrev_inner:
    testq   %rbx, %rbx
    jz      bitrev_inner_done
    salq    $1, %r11              /* r <<= 1 */
    movq    %rax, %r12            /* use %r12 as temporary */
    andq    $1, %r12
    orq     %r12, %r11            /* r |= (i & 1) */
    shrq    $1, %rax              /* i >>= 1 */
    decq    %rbx
    jmp     bitrev_inner

bitrev_inner_done:
    leaq    (%r11,%r11), %rax     /* %rax = 2*r (double index for y) */
    movupd  (%rdx,%r10,8), %xmm0  /* load x[2*i], x[2*i+1] */
    movupd  %xmm0, (%rcx,%rax,8)  /* store to y[2*r], y[2*r+1] */

    incq    %r9
    addq    $2, %r10
    jmp     bitrev_outer

bitrev_done:

    /* ---------- FFT stages (Cooley-Tukey) ---------- */
    movq    $1, %r8               /* %r8 = half = 1 */
    movq    %rdi, %r9
    shrq    $1, %r9               /* %r9 = step = n/2 */
    testq   %r9, %r9
    jz      fft_end               /* n == 1, no stages */

stage_loop:
    /* Compute byte strides */
    movq    %r8, %r13
    salq    $4, %r13              /* %r13 = half_bytes = half * 16 */
    movq    %r9, %r12
    salq    $4, %r12              /* %r12 = step_bytes = step * 16 */

    xorq    %r11, %r11            /* %r11 = s = 0 */

s_loop:
    cmpq    %rdi, %r11
    jge     stage_next

    /* base_a_ptr = y + 16*s */
    leaq    (%rcx, %r11, 8), %r15
    salq    $1, %r15              /* %r15 = y + 16*s */

    /* base_b_ptr = base_a_ptr + half_bytes */
    leaq    (%r15, %r13), %r10

    /* twiddle_ptr = tw */
    movq    %rsi, %r14

    xorq    %rax, %rax            /* %rax = j = 0 */
    xorq    %rdx, %rdx            /* %rdx = 2*j = 0 */

j_loop:
    cmpq    %r8, %rax
    jge     s_next

    /* Load twiddle factor (wr, wi) */
    movupd  (%r14), %xmm0

    /* Load a = y[2*(s+j)] */
    movupd  (%r15,%rdx,8), %xmm4

    /* Load b = y[2*(s+j+half)] */
    movupd  (%r10,%rdx,8), %xmm5

    /* ---- Complex multiplication: (tr, ti) = (wr, wi) * (br, bi) ---- */
    movapd  %xmm5, %xmm1          /* xmm1 = b */
    movapd  %xmm0, %xmm2          /* xmm2 = twiddle */
    mulpd   %xmm1, %xmm2          /* xmm2 = (wr*br, wi*bi) */

    movapd  %xmm5, %xmm3          /* xmm3 = b */
    shufpd  $1, %xmm3, %xmm3      /* xmm3 = (bi, br) */
    mulpd   %xmm0, %xmm3          /* xmm3 = (wr*bi, wi*br) */

    movapd  %xmm2, %xmm1
    shufpd  $1, %xmm1, %xmm1      /* xmm1 = (wi*bi, wr*br) */
    subpd   %xmm1, %xmm2          /* xmm2 = (wr*br - wi*bi, wi*bi - wr*br) = (tr, -tr) */

    movapd  %xmm3, %xmm1
    shufpd  $1, %xmm1, %xmm1      /* xmm1 = (wi*br, wr*bi) */
    addpd   %xmm1, %xmm3          /* xmm3 = (wr*bi + wi*br, wi*br + wr*bi) = (ti, ti) */

    shufpd  $0, %xmm3, %xmm2      /* xmm2 = (tr, ti) */

    /* ---- Butterfly ---- */
    movapd  %xmm4, %xmm3          /* xmm3 = a */
    subpd   %xmm2, %xmm3          /* xmm3 = a - (tr, ti) = new_b */
    addpd   %xmm2, %xmm4          /* xmm4 = a + (tr, ti) = new_a */

    /* Store results */
    movupd  %xmm4, (%r15,%rdx,8)  /* store new_a */
    movupd  %xmm3, (%r10,%rdx,8)  /* store new_b */

    /* Increment loop variables */
    incq    %rax
    addq    $2, %rdx
    addq    %r12, %r14            /* twiddle_ptr += step_bytes */
    jmp     j_loop

s_next:
    addq    %r8, %r11
    addq    %r8, %r11             /* s += 2*half = len */
    jmp     s_loop

stage_next:
    salq    $1, %r8               /* half *= 2 */
    shrq    $1, %r9               /* step /= 2 */
    testq   %r9, %r9
    jnz     stage_loop

fft_end:
    /* Restore stack and callee-saved registers */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size fft, .-fft
