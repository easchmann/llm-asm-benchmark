/* fft.S - iterative Cooley-Tukey FFT, in-place not required */
    .text
    .globl fft
    .type fft, @function

/* 
   void fft(long n, const double *tw, const double *x, double *y)
   - n:      number of complex samples (power of 2, >= 1)
   - tw:     twiddle factors, n/2 complex numbers (interleaved real, imag)
   - x:      input complex array
   - y:      output complex array
*/

fft:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save args */
    movq    %rdi, %r10          /* n */
    movq    %rsi, %r11          /* tw */
    movq    %rdx, %r12          /* x */
    movq    %rcx, %r13          /* y */

    /* Handle n == 1: copy one complex number */
    cmpq    $1, %r10
    jne     .Linit

    movsd   (%r12), %xmm0
    movsd   8(%r12), %xmm1
    movsd   %xmm0, (%r13)
    movsd   %xmm1, 8(%r13)
    jmp     .Ldone

.Linit:
    /* Allocate stack for bit-reversal permutation and temp buffer */
    /* We will use stack for temp copy of y, since y may not be aligned */
    movq    %r10, %rax
    shlq    $4, %rax            /* 16*n bytes for temp (complex) */
    subq    %rax, %rsp
    movq    %rsp, %r14          /* r14 = temp buffer */

    /* Bit-reversal permutation */
    movq    %r10, %rax
    shrq    $1, %rax            /* rax = n/2 */
    xorl    %ecx, %ecx          /* j = 0 */
.Lbitrev:
    cmpq    %r10, %rcx
    jge     .Lbitrev_done
    /* copy x[j] to temp[rev] */
    movq    %rcx, %rdx
    call    bit_reverse         /* rdx = reverse bits of rcx (log2(n) bits) */
    /* rdx index */
    shlq    $4, %rdx            /* offset in bytes (complex = 16 bytes) */
    shlq    $4, %rcx
    movsd   (%r12,%rcx), %xmm0
    movsd   8(%r12,%rcx), %xmm1
    movsd   %xmm0, (%r14,%rdx)
    movsd   %xmm1, 8(%r14,%rdx)
    shrq    $4, %rcx
    incq    %rcx
    jmp     .Lbitrev
.Lbitrev_done:

    /* Now do iterative FFT on temp buffer, finally store to y */
    movq    %r14, %r15          /* ptr to current array */
    movl    $1, %ebx            /* len = 1 */
.Llen_loop:
    movq    %r10, %rax
    cmpq    %rax, %rbx
    jge     .Lcopy_out

    /* for (i = 0; i < n; i += 2*len) */
    xorl    %esi, %esi          /* i = 0 */
.Li_loop:
    cmpq    %r10, %rsi
    jge     .Lnext_len

    /* twiddle index = (i / (2*len)) * len? Actually iteratively: for k = 0..len-1 */
    xorl    %edi, %edi          /* k = 0 */
.Lk_loop:
    cmpq    %rbx, %rdi
    jge     .Lnext_i

    /* Compute indices */
    leaq    (%rsi,%rdi), %rax        /* i+k */
    shlq    $4, %rax                 /* byte offset */
    leaq    (%r15,%rax), %rcx        /* &a[i+k] */
    leaq    (%rsi,%rdi), %rax
    addq    %rbx, %rax               /* i+k+len */
    shlq    $4, %rax
    leaq    (%r15,%rax), %rdx        /* &b[i+k+len] */

    /* twiddle = tw[ (i/(2*len))*len + k ] = tw[ (i/2) + k ]? */
    /* Actually for stage len, twiddle index = (i/(2*len)) * len + k = (i/2) + k */
    movq    %rsi, %rax
    shrq    $1, %rax                 /* i/2 */
    addq    %rdi, %rax               /* + k */
    shlq    $4, %rax                 /* byte offset */
    leaq    (%r11,%rax), %r8         /* &tw[index] */

    /* Load a and b */
    movsd   (%rcx), %xmm0            /* a.re */
    movsd   8(%rcx), %xmm1           /* a.im */
    movsd   (%rdx), %xmm2            /* b.re */
    movsd   8(%rdx), %xmm3           /* b.im */

    /* Load twiddle */
    movsd   (%r8), %xmm4             /* tw.re */
    movsd   8(%r8), %xmm5            /* tw.im */

    /* Compute b * twiddle */
    /* b.re*tw.re - b.im*tw.im */
    movsd   %xmm2, %xmm6
    mulsd   %xmm4, %xmm6             /* b.re*tw.re */
    movsd   %xmm3, %xmm7
    mulsd   %xmm5, %xmm7             /* b.im*tw.im */
    subsd   %xmm7, %xmm6             /* real part */

    /* b.re*tw.im + b.im*tw.re */
    movsd   %xmm2, %xmm7
    mulsd   %xmm5, %xmm7             /* b.re*tw.im */
    movsd   %xmm3, %xmm8
    mulsd   %xmm4, %xmm8             /* b.im*tw.re */
    addsd   %xmm8, %xmm7             /* imag part */

    /* Now a + temp and a - temp */
    movsd   %xmm0, %xmm8
    addsd   %xmm6, %xmm8             /* a.re + t.re */
    movsd   %xmm1, %xmm9
    addsd   %xmm7, %xmm9             /* a.im + t.im */
    movsd   %xmm0, %xmm10
    subsd   %xmm6, %xmm10            /* a.re - t.re */
    movsd   %xmm1, %xmm11
    subsd   %xmm7, %xmm11            /* a.im - t.im */

    /* Store back */
    movsd   %xmm8, (%rcx)
    movsd   %xmm9, 8(%rcx)
    movsd   %xmm10, (%rdx)
    movsd   %xmm11, 8(%rdx)

    incq    %rdi
    jmp     .Lk_loop

.Lnext_i:
    movq    %rbx, %rax
    shlq    $1, %rax                 /* 2*len */
    addq    %rax, %rsi
    jmp     .Li_loop

.Lnext_len:
    shlq    $1, %rbx                 /* len *= 2 */
    jmp     .Llen_loop

.Lcopy_out:
    /* copy temp buffer to y */
    movq    %r10, %rax
    shlq    $4, %rax                 /* 16*n bytes */
    xorl    %ecx, %ecx
.Lcopy:
    cmpq    %rax, %rcx
    jge     .Lcleanup
    movsd   (%r14,%rcx), %xmm0
    movsd   %xmm0, (%r13,%rcx)
    movsd   8(%r14,%rcx), %xmm1
    movsd   %xmm1, 8(%r13,%rcx)
    addq    $16, %rcx
    jmp     .Lcopy

.Lcleanup:
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone:
    popq    %rbp
    ret

/* Helper: bit_reverse - input in rcx, output in rdx */
bit_reverse:
    movq    %r10, %r9          /* n */
    /* find log2(n) */
    xorl    %eax, %eax
    movq    %r9, %rdx
    decl    %rdx
.Llog:
    incq    %rax
    shrq    $1, %rdx
    jnz     .Llog
    /* rax = log2(n) */
    xorl    %edx, %edx
    movq    %rcx, %r8
    xorl    %esi, %esi
.Lrev_loop:
    testq   %rax, %rax
    jz      .Lrev_done
    shlq    $1, %rdx
    andq    $1, %r8
    orq     %r8, %rdx
    shrq    $1, %rcx
    movq    %rcx, %r8
    decq    %rax
    jmp     .Lrev_loop
.Lrev_done:
    ret

.size fft, .-fft
.section .note.GNU-stack,"",@progbits
