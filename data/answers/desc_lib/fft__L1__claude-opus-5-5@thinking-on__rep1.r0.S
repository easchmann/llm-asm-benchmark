    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx

    # logn = bsr(n)
    bsrq    %rdi, %r8

    # ---- bit-reversal copy: y[rev(j)] = x[j] ----
    xorq    %r9, %r9                # j = 0
.Lbr_loop:
    cmpq    %rdi, %r9
    jae     .Lbr_done
    movq    %r9, %r10
    xorl    %eax, %eax              # rev = 0
    movq    %r8, %r11               # bit count
    testq   %r11, %r11
    jz      .Lbr_copy
.Lbr_bits:
    shrq    $1, %r10                # CF = low bit
    adcq    %rax, %rax              # rev = 2*rev + bit
    decq    %r11
    jnz     .Lbr_bits
.Lbr_copy:
    movq    %r9, %r10
    shlq    $4, %r10
    vmovupd (%rdx,%r10), %xmm0
    shlq    $4, %rax
    vmovupd %xmm0, (%rcx,%rax)
    incq    %r9
    jmp     .Lbr_loop
.Lbr_done:

    # ---- butterfly stages ----
    movq    $1, %r8                 # h = 1
    movq    %rdi, %rax
    shlq    $3, %rax                # twiddle stride bytes = (n/2)*16 = n*8
.Lstage:
    cmpq    %rdi, %r8
    jae     .Lend
    movq    %r8, %rbx
    shlq    $4, %rbx                # h*16 bytes
    xorq    %r9, %r9                # i = 0
.Lblock:
    cmpq    %rdi, %r9
    jae     .Lnext_stage
    movq    %r9, %rdx
    shlq    $4, %rdx
    addq    %rcx, %rdx              # rdx = &y[i]
    movq    %r8, %r10               # k counter = h
    movq    %rsi, %r11              # twiddle pointer
.Linner:
    vmovupd   (%rdx,%rbx), %xmm1    # b = (br, bi)
    vmovddup  (%r11), %xmm2         # (wr, wr)
    vmovddup  8(%r11), %xmm3        # (wi, wi)
    vmulpd    %xmm2, %xmm1, %xmm4   # (br*wr, bi*wr)
    vpermilpd $1, %xmm1, %xmm5      # (bi, br)
    vmulpd    %xmm3, %xmm5, %xmm5   # (bi*wi, br*wi)
    vaddsubpd %xmm5, %xmm4, %xmm4   # (br*wr - bi*wi, bi*wr + br*wi)
    vmovupd   (%rdx), %xmm0         # a
    vaddpd    %xmm4, %xmm0, %xmm6   # a + t
    vsubpd    %xmm4, %xmm0, %xmm7   # a - t
    vmovupd   %xmm6, (%rdx)
    vmovupd   %xmm7, (%rdx,%rbx)
    addq    $16, %rdx
    addq    %rax, %r11
    decq    %r10
    jnz     .Linner
    leaq    (%r9,%r8,2), %r9        # i += 2h
    jmp     .Lblock
.Lnext_stage:
    shlq    $1, %r8                 # h *= 2
    shrq    $1, %rax                # stride halves
    jmp     .Lstage

.Lend:
    vzeroupper
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
