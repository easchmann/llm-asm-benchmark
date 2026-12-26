/* x86-64 AT&T syntax, SysV ABI
 *
 * void fft(long n, const double *tw, const double *x, double *y)
 *
 * Iterative (no recursion, no calls to other functions) radix-2
 * decimation-in-frequency FFT.
 *
 * Algorithm: process the data level by level (block size m = n, n/2, n/4, ...)
 * using two ping-ponged scratch buffers on the stack. At each level, every
 * block of size m is split into an "a" half (sum) and a "b" half
 * (difference * twiddle), written contiguously (a-half then b-half) into the
 * destination buffer -- this is exactly the standard DIF recursion unrolled
 * breadth-first. After all levels, the result sits in bit-reversed order;
 * a final bit-reversal permutation writes the result into y.
 *
 * tw_m = omega^m for 0 <= m < n/2, omega = e^{-2 pi i / n}. At level with
 * current block size m, the needed twiddle for index j (0<=j<m/2) is
 * omega_m^j = omega_n^{j*(n/m)} = tw[j * step], where step = n/m, which
 * starts at 1 (m=n) and doubles every level.
 */

    .text
    .globl fft
fft:
    cmp     $1, %rdi
    jne     .Lmain

    /* trivial case: n == 1, no twiddles, y[0] = x[0] */
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret

.Lmain:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx          /* rbx = n (kept for whole function) */
    mov     %rsi, %r12          /* r12 = tw pointer */

    /* allocate two scratch buffers of n complex numbers each: n*32 bytes */
    mov     %rbx, %rax
    shl     $5, %rax
    sub     %rax, %rsp

    /* copy x (still in %rdx) into bufA = %rsp */
    xor     %rsi, %rsi          /* i = 0 */
.Lcopy:
    cmp     %rbx, %rsi
    jge     .Lcopy_done
    mov     %rsi, %rax
    shl     $4, %rax
    movsd   (%rdx,%rax), %xmm0
    movsd   8(%rdx,%rax), %xmm1
    movsd   %xmm0, (%rsp,%rax)
    movsd   %xmm1, 8(%rsp,%rax)
    inc     %rsi
    jmp     .Lcopy
.Lcopy_done:

    mov     %rsp, %r13          /* curSrc = bufA */
    mov     %rbx, %rax
    shl     $4, %rax
    lea     (%rsp,%rax), %r14   /* curDst = bufB = rsp + n*16 */

    mov     $1, %r15            /* step = 1 */
    mov     %rbx, %rdi          /* m = n */

.Llevel_loop:
    cmp     $1, %rdi
    jle     .Llevel_done

    mov     %rdi, %rsi          /* half = m/2 */
    shr     $1, %rsi

    mov     %rbx, %rax
    xor     %rdx, %rdx
    div     %rdi                /* rax = n/m = nblocks */
    mov     %rax, %r9

    xor     %r8, %r8            /* block = 0 */
    xor     %r10, %r10          /* base = 0 (element index) */
.Lblock_loop:
    cmp     %r9, %r8
    jge     .Llevel_block_done

    xor     %r11, %r11          /* j = 0 */
.Linner_loop:
    cmp     %rsi, %r11
    jge     .Linner_done

    mov     %r10, %rax
    add     %r11, %rax          /* idx1 = base+j */
    mov     %rax, %rdx
    add     %rsi, %rax          /* idx2 = idx1+half */
    shl     $4, %rdx
    shl     $4, %rax

    movsd   (%r13,%rdx), %xmm0  /* Re(x_j) */
    movsd   8(%r13,%rdx), %xmm1 /* Im(x_j) */
    movsd   (%r13,%rax), %xmm2  /* Re(x_{j+half}) */
    movsd   8(%r13,%rax), %xmm3 /* Im(x_{j+half}) */

    movapd  %xmm0, %xmm4
    addsd   %xmm2, %xmm4        /* Re(a) */
    movapd  %xmm1, %xmm5
    addsd   %xmm3, %xmm5        /* Im(a) */

    subsd   %xmm2, %xmm0        /* Re(diff) */
    subsd   %xmm3, %xmm1        /* Im(diff) */

    mov     %r11, %rax
    imul    %r15, %rax          /* j*step */
    shl     $4, %rax
    movsd   (%r12,%rax), %xmm6  /* Re(tw) */
    movsd   8(%r12,%rax), %xmm7 /* Im(tw) */

    movapd  %xmm0, %xmm8
    mulsd   %xmm6, %xmm8
    movapd  %xmm1, %xmm9
    mulsd   %xmm7, %xmm9
    subsd   %xmm9, %xmm8        /* Re(b) = diffRe*twRe - diffIm*twIm */

    movapd  %xmm0, %xmm10
    mulsd   %xmm7, %xmm10
    movapd  %xmm1, %xmm11
    mulsd   %xmm6, %xmm11
    addsd   %xmm11, %xmm10      /* Im(b) = diffRe*twIm + diffIm*twRe */

    mov     %r10, %rax
    add     %r11, %rax          /* base+j */
    shl     $4, %rax
    movsd   %xmm4, (%r14,%rax)
    movsd   %xmm5, 8(%r14,%rax)

    mov     %r10, %rdx
    add     %rsi, %rdx
    add     %r11, %rdx          /* base+half+j */
    shl     $4, %rdx
    movsd   %xmm8, (%r14,%rdx)
    movsd   %xmm10, 8(%r14,%rdx)

    inc     %r11
    jmp     .Linner_loop
.Linner_done:

    add     %rdi, %r10          /* base += m */
    inc     %r8
    jmp     .Lblock_loop
.Llevel_block_done:

    xchg    %r13, %r14          /* swap src/dst buffers */
    mov     %rsi, %rdi          /* m = half */
    shl     $1, %r15            /* step *= 2 */
    jmp     .Llevel_loop

.Llevel_done:
    /* compute bits = log2(n) */
    mov     %rbx, %rax
    xor     %r9, %r9
.Lbits_loop:
    cmp     $1, %rax
    je      .Lbits_done
    shr     $1, %rax
    inc     %r9
    jmp     .Lbits_loop
.Lbits_done:

    /* final bit-reversal permutation: y[bitrev(p)] = curSrc[p] */
    xor     %r8, %r8            /* p = 0 */
.Lperm_loop:
    cmp     %rbx, %r8
    jge     .Lperm_done

    mov     %r8, %rax
    xor     %r11, %r11          /* result = 0 */
    mov     %r9, %rdx           /* bit countdown */
.Lrev_loop:
    test    %rdx, %rdx
    jz      .Lrev_done
    shl     $1, %r11
    mov     %rax, %r10
    and     $1, %r10
    or      %r10, %r11
    shr     $1, %rax
    dec     %rdx
    jmp     .Lrev_loop
.Lrev_done:

    mov     %r8, %rax
    shl     $4, %rax
    movsd   (%r13,%rax), %xmm0
    movsd   8(%r13,%rax), %xmm1

    mov     %r11, %rdx
    shl     $4, %rdx
    movsd   %xmm0, (%rcx,%rdx)
    movsd   %xmm1, 8(%rcx,%rdx)

    inc     %r8
    jmp     .Lperm_loop
.Lperm_done:

    mov     %rbx, %rax
    shl     $5, %rax
    add     %rax, %rsp

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
