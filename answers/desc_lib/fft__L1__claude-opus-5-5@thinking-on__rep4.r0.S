    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # ---- bit-reversal permutation copy: y[rev(i)] = x[i] ----
    bsfq    %rdi, %r8               # r8 = log2(n)
    xorq    %r9, %r9                # i = 0
.Lcopy_loop:
    movq    %r9, %rax
    xorq    %r10, %r10              # rev = 0
    movq    %r8, %r11
    testq   %r11, %r11
    jz      .Lrev_done
.Lrev_loop:
    shrq    $1, %rax
    adcq    %r10, %r10
    decq    %r11
    jnz     .Lrev_loop
.Lrev_done:
    movq    %r9, %rax
    shlq    $4, %rax
    vmovupd (%rdx,%rax), %xmm0
    shlq    $4, %r10
    vmovupd %xmm0, (%rcx,%r10)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lcopy_loop

    # ---- butterfly stages ----
    movq    $1, %r12                # h = 1
    movq    %rdi, %r13
    shrq    $1, %r13                # s = n/2 (twiddle stride)
    movq    %rdi, %rbx
    shlq    $4, %rbx
    addq    %rcx, %rbx              # end = y + n*16

.Lstage:
    cmpq    %rdi, %r12
    jae     .Ldone
    movq    %r12, %r9
    shlq    $4, %r9                 # h bytes
    movq    %r13, %r11
    shlq    $4, %r11                # twiddle step bytes
    movq    %rcx, %r8               # group pointer

.Lgroup:
    movq    %rsi, %r10              # tw pointer
    xorq    %rax, %rax              # j = 0
    movq    %r8, %rdx               # pa
.Lbfly:
    vmovddup    (%r10), %xmm2       # (wr, wr)
    vmovddup    8(%r10), %xmm3      # (wi, wi)
    vmovupd     (%rdx,%r9), %xmm1   # b = (br, bi)
    vmulpd      %xmm2, %xmm1, %xmm4 # (br*wr, bi*wr)
    vpermilpd   $1, %xmm1, %xmm5    # (bi, br)
    vmulpd      %xmm3, %xmm5, %xmm5 # (bi*wi, br*wi)
    vaddsubpd   %xmm5, %xmm4, %xmm4 # (br*wr - bi*wi, bi*wr + br*wi)
    vmovupd     (%rdx), %xmm0       # a
    vaddpd      %xmm4, %xmm0, %xmm6
    vsubpd      %xmm4, %xmm0, %xmm7
    vmovupd     %xmm6, (%rdx)
    vmovupd     %xmm7, (%rdx,%r9)
    addq    $16, %rdx
    addq    %r11, %r10
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lbfly

    leaq    (%r8,%r9,2), %r8
    cmpq    %rbx, %r8
    jb      .Lgroup

    shlq    $1, %r12
    shrq    $1, %r13
    jmp     .Lstage

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
