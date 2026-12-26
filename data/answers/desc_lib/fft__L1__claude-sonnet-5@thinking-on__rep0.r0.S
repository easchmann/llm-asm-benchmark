# fft.S - naive O(n^2) implementation matching the given specification
#
# void fft(long n, const double *tw, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = tw
#   rdx = x
#   rcx = y

    .globl fft
    .text
    .p2align 4
fft:
    cmpq    $1, %rdi
    jne     .Lgeneral

    /* n == 1: w(0) = 1, y[0] = x[0] */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret

.Lgeneral:
    movq    %rdi, %r8          /* r8  = n                         */
    movq    %r8, %r9
    shrq    $1, %r9            /* r9  = half = n/2                */
    xorq    %r10, %r10         /* r10 = k                         */

.Lkloop:
    cmpq    %r8, %r10
    jge     .Ldone

    xorpd   %xmm0, %xmm0       /* yr accumulator */
    xorpd   %xmm1, %xmm1       /* yi accumulator */
    xorq    %r11, %r11         /* r11 = j                         */
    xorq    %rdi, %rdi         /* rdi = m = (j*k) mod n, starts at 0 */

.Ljloop:
    cmpq    %r8, %r11
    jge     .Ljdone

    movq    %r11, %rax
    shlq    $1, %rax
    movsd   (%rdx,%rax,8), %xmm2    /* xr = x[j].re */
    movsd   8(%rdx,%rax,8), %xmm3   /* xi = x[j].im */

    movq    %rdi, %rax
    cmpq    %r9, %rax
    jl      .Lwlow

    /* m >= half: w = -tw[m - half] */
    subq    %r9, %rax
    shlq    $1, %rax
    movsd   (%rsi,%rax,8), %xmm4
    movsd   8(%rsi,%rax,8), %xmm5
    xorpd   %xmm6, %xmm6
    subsd   %xmm4, %xmm6
    movapd  %xmm6, %xmm4
    xorpd   %xmm6, %xmm6
    subsd   %xmm5, %xmm6
    movapd  %xmm6, %xmm5
    jmp     .Lwdone

.Lwlow:
    /* m < half: w = tw[m] */
    shlq    $1, %rax
    movsd   (%rsi,%rax,8), %xmm4
    movsd   8(%rsi,%rax,8), %xmm5

.Lwdone:
    /* complex multiply-accumulate: y += x[j] * w */
    movapd  %xmm2, %xmm6
    mulsd   %xmm4, %xmm6       /* xr*wr */
    movapd  %xmm3, %xmm7
    mulsd   %xmm5, %xmm7       /* xi*wi */
    subsd   %xmm7, %xmm6       /* xr*wr - xi*wi */
    addsd   %xmm6, %xmm0

    movapd  %xmm2, %xmm6
    mulsd   %xmm5, %xmm6       /* xr*wi */
    movapd  %xmm3, %xmm7
    mulsd   %xmm4, %xmm7       /* xi*wr */
    addsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm1

    /* m = (m + k) mod n */
    addq    %r10, %rdi
    cmpq    %r8, %rdi
    jl      .Lnowrap
    subq    %r8, %rdi
.Lnowrap:

    incq    %r11
    jmp     .Ljloop

.Ljdone:
    movq    %r10, %rax
    shlq    $1, %rax
    movsd   %xmm0, (%rcx,%rax,8)
    movsd   %xmm1, 8(%rcx,%rax,8)

    incq    %r10
    jmp     .Lkloop

.Ldone:
    ret
