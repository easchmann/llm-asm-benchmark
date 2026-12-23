    .text
    .globl trmv
    .type trmv, @function

/* void trmv(long n, const double *L, const double *x, double *y)
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
 */
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r8, %r8            /* i = 0 */
    movq    %rsi, %r9           /* row = L + i*n */

.Lrow:
    leaq    1(%r8), %r10        /* m = i+1 elements in this row */
    xorq    %r11, %r11          /* j = 0 */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    /* ---- 8 doubles per iteration ---- */
    movq    %r10, %rax
    subq    $8, %rax
    js      .Lmain_done

.Lmain:
    vmovupd 0(%r9,%r11,8), %ymm2
    vmovupd 32(%r9,%r11,8), %ymm3
    vmulpd  0(%rdx,%r11,8), %ymm2, %ymm2
    vmulpd  32(%rdx,%r11,8), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $8, %r11
    cmpq    %rax, %r11
    jbe     .Lmain

.Lmain_done:
    vaddpd  %ymm1, %ymm0, %ymm0

    /* ---- one 4-wide step if it fits ---- */
    movq    %r10, %rax
    subq    $4, %rax
    js      .Ltail4_done
    cmpq    %rax, %r11
    ja      .Ltail4_done

    vmovupd 0(%r9,%r11,8), %ymm2
    vmulpd  0(%rdx,%r11,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r11

.Ltail4_done:
    /* horizontal sum ymm0 -> xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* ---- scalar remainder (0..3 elements) ---- */
.Lscalar:
    cmpq    %r10, %r11
    jae     .Lrow_done
    vmovsd  0(%r9,%r11,8), %xmm2
    vmulsd  0(%rdx,%r11,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    jmp     .Lscalar

.Lrow_done:
    vmovsd  %xmm0, (%rcx,%r8,8)

    leaq    (%r9,%rdi,8), %r9   /* next row */
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow

    vzeroupper
.Ldone:
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
