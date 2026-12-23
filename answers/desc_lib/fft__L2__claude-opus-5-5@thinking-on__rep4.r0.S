    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    # ---------- bit-reversal permutation copy: y[rev(i)] = x[i] ----------
    xorl    %eax, %eax              # i = 0
    xorl    %r9d, %r9d              # j = rev(i) = 0
    movq    %rdi, %r10
    shrq    $1, %r10                # nhalf = n >> 1
.Lbr_loop:
    movq    %rax, %r11
    shlq    $4, %r11
    vmovupd (%rdx,%r11), %xmm0      # x[i]
    movq    %r9, %r11
    shlq    $4, %r11
    vmovupd %xmm0, (%rcx,%r11)      # y[j] = x[i]
    movq    %r10, %r8               # bit = n/2
.Lbr_rev:
    testq   %r8, %r9
    jz      .Lbr_set
    xorq    %r8, %r9
    shrq    $1, %r8
    jmp     .Lbr_rev
.Lbr_set:
    orq     %r8, %r9
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lbr_loop

    # ---------- iterative butterflies ----------
    shlq    $4, %rdi                # rdi = n*16 (total bytes)
    movq    %rdi, %rdx
    shrq    $1, %rdx                # rdx = stride bytes in tw = (n/2)*16
    movl    $16, %r8d               # r8 = half size in bytes (half = 1)
.Lstage:
    cmpq    %rdi, %r8
    jae     .Ldone
    xorl    %r10d, %r10d            # block offset
.Lblock:
    movq    %rsi, %rax              # twiddle pointer
    xorl    %r11d, %r11d            # j offset within half
.Linner:
    leaq    (%rcx,%r10), %r9
    addq    %r11, %r9               # r9 = &y[k+j]
    vmovupd (%r9,%r8), %xmm1        # b = y[k+j+half] = (br, bi)
    vmovddup (%rax), %xmm2          # (wr, wr)
    vmovddup 8(%rax), %xmm3         # (wi, wi)
    vpermilpd $1, %xmm1, %xmm4      # (bi, br)
    vmulpd  %xmm1, %xmm2, %xmm2     # (wr*br, wr*bi)
    vmulpd  %xmm4, %xmm3, %xmm3     # (wi*bi, wi*br)
    vaddsubpd %xmm3, %xmm2, %xmm2   # (wr*br - wi*bi, wr*bi + wi*br) = t
    vmovupd (%r9), %xmm0            # a
    vaddpd  %xmm2, %xmm0, %xmm5     # a + t
    vsubpd  %xmm2, %xmm0, %xmm6     # a - t
    vmovupd %xmm5, (%r9)
    vmovupd %xmm6, (%r9,%r8)
    addq    %rdx, %rax
    addq    $16, %r11
    cmpq    %r8, %r11
    jb      .Linner
    leaq    (%r10,%r8,2), %r10      # next block
    cmpq    %rdi, %r10
    jb      .Lblock
    addq    %r8, %r8                # half *= 2
    shrq    $1, %rdx                # stride /= 2
    jmp     .Lstage
.Ldone:
    vzeroupper
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
