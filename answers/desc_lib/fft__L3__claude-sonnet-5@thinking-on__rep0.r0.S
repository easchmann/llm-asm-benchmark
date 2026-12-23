/* x86-64 AT&T syntax implementation of:
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative radix-2 decimation-in-time Cooley-Tukey FFT.
 * Step 1: bit-reversal permutation copy from x into y.
 * Step 2: log2(n) butterfly stages performed in place on y,
 *         using twiddle factors from tw (tw[m] = e^{-2*pi*i*m/n}).
 */

    .text
    .globl fft
    .type fft, @function
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15      /* r15 = n                     */
    mov     %rsi, %r13      /* r13 = tw                    */
    mov     %rdx, %r12      /* r12 = x (used only in copy) */
    mov     %rcx, %rbx      /* rbx = y                     */

    bsfq    %r15, %r10      /* r10 = log2(n) (also stage counter) */

    /* ---- bit-reversal permutation copy: y[bitrev(i)] = x[i] ---- */
    xor     %rax, %rax             /* i = 0 */
.Lbitrev_loop:
    cmp     %r15, %rax
    jge     .Lbitrev_done

    mov     %rax, %r8              /* tmp = i   */
    xor     %r9, %r9                /* rev = 0  */
    mov     %r10, %r11               /* counter = log2n */
.Lrevbit_loop:
    test    %r11, %r11
    jz      .Lrevbit_done
    shl     $1, %r9
    mov     %r8, %rcx
    and     $1, %rcx
    or      %rcx, %r9
    shr     $1, %r8
    dec     %r11
    jmp     .Lrevbit_loop
.Lrevbit_done:

    mov     %rax, %rdx
    shl     $4, %rdx                /* byte offset of x[i] */
    mov     %r9, %rcx
    shl     $4, %rcx                 /* byte offset of y[rev] */

    movupd  (%r12,%rdx), %xmm0
    movupd  %xmm0, (%rbx,%rcx)

    inc     %rax
    jmp     .Lbitrev_loop
.Lbitrev_done:

    /* ---- butterfly stages ---- */
    mov     $1, %r8                 /* half = 1            */
    mov     %r15, %r9
    shr     $1, %r9                   /* step = n/2           */
    /* r10 already holds log2n = number of stages */

.Lstage_loop:
    test    %r10, %r10
    jz      .Lstage_done

    mov     %r8, %r14
    shl     $1, %r14                   /* s = half*2 */

    xor     %r11, %r11                  /* b = 0 (block start) */
.Lblock_loop:
    cmp     %r15, %r11
    jge     .Lblock_done

    xor     %rdx, %rdx                  /* j = 0 */
.Lj_loop:
    cmp     %r8, %rdx
    jge     .Lj_done

    /* tidx = j * step ; tw_addr = tw + tidx*16 */
    mov     %rdx, %rax
    imul    %r9, %rax
    shl     $4, %rax
    lea     (%r13,%rax), %rsi

    /* idx_a = b + j ; addr_a = y + idx_a*16 */
    lea     (%r11,%rdx), %rcx
    shl     $4, %rcx
    lea     (%rbx,%rcx), %rdi

    /* addr_b = addr_a + half*16 */
    mov     %r8, %rcx
    shl     $4, %rcx
    lea     (%rdi,%rcx), %r12

    movsd   (%rsi), %xmm0        /* wr */
    movsd   8(%rsi), %xmm1        /* wi */

    movsd   (%r12), %xmm2          /* br */
    movsd   8(%r12), %xmm3           /* bi */

    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4             /* br*wr */
    movsd   %xmm3, %xmm5
    mulsd   %xmm1, %xmm5              /* bi*wi */
    subsd   %xmm5, %xmm4                /* tr = br*wr - bi*wi */

    movsd   %xmm2, %xmm5
    mulsd   %xmm1, %xmm5                /* br*wi */
    movsd   %xmm3, %xmm6
    mulsd   %xmm0, %xmm6                 /* bi*wr */
    addsd   %xmm6, %xmm5                   /* ti = br*wi + bi*wr */

    movsd   (%rdi), %xmm6                   /* ar */
    movsd   8(%rdi), %xmm7                    /* ai */

    movsd   %xmm6, %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm0, (%rdi)                      /* y[idx_a].re = ar+tr */

    movsd   %xmm7, %xmm1
    addsd   %xmm5, %xmm1
    movsd   %xmm1, 8(%rdi)                      /* y[idx_a].im = ai+ti */

    movsd   %xmm6, %xmm0
    subsd   %xmm4, %xmm0
    movsd   %xmm0, (%r12)                        /* y[idx_b].re = ar-tr */

    movsd   %xmm7, %xmm1
    subsd   %xmm5, %xmm1
    movsd   %xmm1, 8(%r12)                        /* y[idx_b].im = ai-ti */

    inc     %rdx
    jmp     .Lj_loop
.Lj_done:

    add     %r14, %r11               /* b += s */
    jmp     .Lblock_loop
.Lblock_done:

    shl     $1, %r8                   /* half *= 2 */
    shr     $1, %r9                    /* step /= 2 */
    dec     %r10
    jmp     .Lstage_loop
.Lstage_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size fft, .-fft
