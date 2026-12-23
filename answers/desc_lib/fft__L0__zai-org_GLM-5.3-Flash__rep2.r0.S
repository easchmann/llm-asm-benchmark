/* FFT (radix-2, decimation-in-time, iterative), matching the reference C code.
   GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.

   void fft(long n, const double *tw, const double *x, double *y)
   %rdi = n, %rsi = tw, %rdx = x, %rcx = y

   Complex data is interleaved: element j -> real at 2j, imag at 2j+1.
   Byte offset for complex index k is 16*k. */

    .text
    .globl fft
    .type  fft, @function
fft:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov    %rcx, %r15            /* %r15 = y pointer (persist)         */
                                  /* %rdi = n, %rsi = tw, %rdx = x      */

    /* ------- bits = number of significant bits: bits=0; while((1<<bits)<n) bits++ ------- */
    xor    %ebp, %ebp            /* bits = 0                           */
    mov    $1, %rax
.Lbits:
    cmp    %rdi, %rax
    jae    .Lbits_done           /* 1 << bits >= n ? stop              */
    shl    $1, %rax
    inc    %rbp
    jmp    .Lbits
.Lbits_done:

    /* ------- bit-reversal permutation: y[2r] = x[2i], y[2r+1] = x[2i+1] ------- */
    xor    %r12, %r12            /* i = 0                              */
.Lrev_i:
    cmp    %rdi, %r12
    jae    .Lrev_done            /* i >= n ? done                      */
    xor    %r13, %r13            /* r = 0                              */
    xor    %r14, %r14            /* b = 0                              */
.Lrev_b:
    cmp    %rbp, %r14
    jae    .Lrev_copy            /* b >= bits ? done                   */
    mov    %r14, %rcx
    mov    %r12, %rax
    shr    %cl, %rax             /* i >> b                             */
    and    $1, %eax              /* (i >> b) & 1                       */
    mov    %rbp, %rcx
    dec    %rcx
    sub    %r14, %rcx            /* bits - 1 - b                       */
    shl    %cl, %rax
    or     %rax, %r13            /* r |= bit << (bits-1-b)             */
    inc    %r14
    jmp    .Lrev_b
.Lrev_copy:
    mov    %r12, %rax
    shl    $4, %rax              /* byte offset 16*i                   */
    mov    %r13, %rbx
    shl    $4, %rbx              /* byte offset 16*r                   */
    movsd  (%rdx,%rax), %xmm0
    movsd  8(%rdx,%rax), %xmm1
    movsd  %xmm0, (%r15,%rbx)
    movsd  %xmm1, 8(%r15,%rbx)
    inc    %r12
    jmp    .Lrev_i
.Lrev_done:

    /* ------- butterfly stages: len = 2; len <= n; len *= 2 ------- */
    mov    $2, %rbx              /* len = 2                            */
    cmp    %rdi, %rbx
    ja     .Lend                 /* n == 1: no stages                  */
.Lstage:
    mov    %rbx, %r11
    shr    $1, %r11              /* half = len / 2                     */
    mov    %rdi, %rax
    xor    %edx, %edx
    div    %rbx                  /* step = n / len                     */
    mov    %rax, %r10            /* %r10 = step                        */
    xor    %r12, %r12            /* s = 0                              */
.Ls:
    cmp    %rdi, %r12
    jae    .Ls_done              /* s >= n ? stage done                */
    xor    %r13, %r13            /* j = 0                              */
.Lj:
    cmp    %r11, %r13
    jae    .Lj_done              /* j >= half ? done                   */

    /* twiddle factor: wr = tw[2*j*step], wi = tw[2*j*step + 1] */
    mov    %r13, %rax
    imul   %r10, %rax
    shl    $4, %rax              /* byte offset 16*j*step              */
    movsd  (%rsi,%rax), %xmm4    /* wr                                 */
    movsd  8(%rsi,%rax), %xmm5   /* wi                                 */

    /* a = y + 16*(s+j), b = y + 16*(s+j+half) = a + 16*half */
    mov    %r12, %rax
    add    %r13, %rax
    shl    $4, %rax
    lea    (%r15,%rax), %r8      /* %r8 = a                            */
    mov    %r11, %r14
    shl    $4, %r14
    lea    (%r8,%r14), %r9       /* %r9 = b                            */

    /* load b[0], b[1] */
    movsd  (%r9), %xmm2          /* b0                                 */
    movsd  8(%r9), %xmm3         /* b1                                 */

    /* tr = wr*b0 - wi*b1 */
    movaps  %xmm4, %xmm0
    mulsd   %xmm2, %xmm0         /* wr * b0                            */
    movaps  %xmm5, %xmm6
    mulsd   %xmm3, %xmm6         /* wi * b1                            */
    subsd   %xmm6, %xmm0         /* tr                                 */

    /* ti = wr*b1 + wi*b0 */
    movaps  %xmm4, %xmm1
    mulsd   %xmm3, %xmm1         /* wr * b1                            */
    mulsd   %xmm2, %xmm5         /* wi * b0                            */
    addsd   %xmm5, %xmm1         /* ti                                 */

    /* load a[0], a[1] */
    movsd  (%r8), %xmm2          /* a0                                 */
    movsd  8(%r8), %xmm3         /* a1                                 */

    /* b[0] = a0 - tr, b[1] = a1 - ti */
    movaps  %xmm2, %xmm6
    subsd   %xmm0, %xmm6
    movsd   %xmm6, (%r9)
    movaps  %xmm3, %xmm6
    subsd   %xmm1, %xmm6
    movsd   %xmm6, 8(%r9)

    /* a[0] += tr, a[1] += ti */
    addsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm3
    movsd   %xmm2, (%r8)
    movsd   %xmm3, 8(%r8)

    inc    %r13
    jmp    .Lj
.Lj_done:
    add    %rbx, %r12            /* s += len                           */
    jmp    .Ls
.Ls_done:
    shl    $1, %rbx              /* len *= 2                           */
    cmp    %rdi, %rbx
    jbe    .Lstage               /* len <= n ? next stage              */
.Lend:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size fft, .-fft
