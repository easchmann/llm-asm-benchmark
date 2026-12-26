/* fft.S
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * System V calling convention:
 *   rdi = n, rsi = tw, rdx = x, rcx = y
 *
 * Complex values are stored interleaved (re,im) as consecutive doubles.
 */
    .text
    .globl  fft
    .type   fft, @function
fft:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* r12 = n  */
    movq    %rsi, %r14              /* r14 = tw */
    movq    %rdx, %r15              /* r15 = x  */
    movq    %rcx, %r13              /* r13 = y  */

    /* bits = log2(n); n is a power of two, so bsr gives it directly */
    bsrq    %r12, %rbx              /* rbx = bits */

    /* ---------------- bit-reversal copy ----------------
     * for i in [0,n): r = reverse of i over `bits` bits
     *                 y[2r] = x[2i]; y[2r+1] = x[2i+1]
     */
    xorl    %r8d, %r8d              /* i = 0 */
.Lcopy_i:
    cmpq    %r12, %r8
    jge     .Lcopy_done

    xorl    %r9d, %r9d              /* r = 0 */
    xorl    %r10d, %r10d            /* b = 0 */
.Lrev_b:
    cmpq    %rbx, %r10
    jge     .Lrev_done
    movq    %r8, %rax
    movq    %r10, %rcx
    shrq    %cl, %rax               /* i >> b */
    andl    $1, %eax                /* (i >> b) & 1 */
    movq    %rbx, %rcx
    subq    %r10, %rcx
    decq    %rcx                    /* bits - 1 - b */
    shlq    %cl, %rax
    orq     %rax, %r9
    incq    %r10
    jmp     .Lrev_b
.Lrev_done:
    movq    %r8, %rax
    shlq    $4, %rax                /* byte offset 16*i of x[2i]   */
    movq    %r9, %rcx
    shlq    $4, %rcx                /* byte offset 16*r of y[2r]   */
    movsd   (%r15,%rax), %xmm0
    movsd   8(%r15,%rax), %xmm1
    movsd   %xmm0, (%r13,%rcx)
    movsd   %xmm1, 8(%r13,%rcx)

    incq    %r8
    jmp     .Lcopy_i
.Lcopy_done:

    /* ---------------- butterfly stages ----------------
     * rbx = len, rbp = half, rdi = step, r8 = s, r9 = j
     */
    movl    $2, %ebx                /* len = 2 (bits no longer needed) */
.Lstage:
    cmpq    %r12, %rbx
    jg      .Lfft_done              /* stop when len > n */

    movq    %rbx, %rbp
    shrq    $1, %rbp                /* half = len / 2 */
    movq    %r12, %rax
    xorl    %edx, %edx
    divq    %rbx                    /* exact: both are powers of two */
    movq    %rax, %rdi              /* step = n / len */

    xorl    %r8d, %r8d              /* s = 0 */
.Ls:
    cmpq    %r12, %r8
    jge     .Ls_done
    xorl    %r9d, %r9d              /* j = 0 */
.Lj:
    cmpq    %rbp, %r9
    jge     .Lj_done

    /* wr = tw[2*j*step], wi = tw[2*j*step+1] */
    movq    %r9, %rax
    imulq   %rdi, %rax              /* j*step */
    shlq    $4, %rax                /* byte offset of tw[2*j*step] */
    movsd   (%r14,%rax), %xmm4      /* wr */
    movsd   8(%r14,%rax), %xmm5     /* wi */

    /* a = y + 16*(s+j), b = a + 16*half */
    leaq    (%r8,%r9), %rax
    shlq    $4, %rax
    leaq    (%r13,%rax), %r10       /* a */
    movq    %rbp, %rcx
    shlq    $4, %rcx
    leaq    (%r10,%rcx), %r11       /* b */

    movsd   (%r11), %xmm0           /* b[0] */
    movsd   8(%r11), %xmm1          /* b[1] */
    movsd   (%r10), %xmm2           /* a[0] */
    movsd   8(%r10), %xmm3          /* a[1] */

    /* tr = wr*b[0] - wi*b[1] */
    movsd   %xmm4, %xmm6
    mulsd   %xmm0, %xmm6            /* wr*b[0] */
    movsd   %xmm5, %xmm7
    mulsd   %xmm1, %xmm7            /* wi*b[1] */
    subsd   %xmm7, %xmm6            /* tr */

    /* ti = wr*b[1] + wi*b[0] */
    movsd   %xmm4, %xmm7
    mulsd   %xmm1, %xmm7            /* wr*b[1] */
    movsd   %xmm5, %xmm8
    mulsd   %xmm0, %xmm8            /* wi*b[0] */
    addsd   %xmm8, %xmm7            /* ti */

    /* b = a - (tr,ti) */
    movsd   %xmm2, %xmm8
    subsd   %xmm6, %xmm8
    movsd   %xmm3, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm8, (%r11)
    movsd   %xmm9, 8(%r11)

    /* a = a + (tr,ti) */
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3
    movsd   %xmm2, (%r10)
    movsd   %xmm3, 8(%r10)

    incq    %r9
    jmp     .Lj
.Lj_done:
    addq    %rbx, %r8               /* s += len */
    jmp     .Ls
.Ls_done:
    addq    %rbx, %rbx              /* len *= 2 */
    jmp     .Lstage
.Lfft_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
