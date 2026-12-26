    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12

    # r8 = log2(n)
    bsfq    %rdi, %r8

    # ---- bit-reversal copy: y[rev(j)] = x[j] ----
    xorq    %r9, %r9                # j = 0
.Lbr_loop:
    cmpq    %rdi, %r9
    jae     .Lbr_done
    movq    %r9, %r10               # tmp = j
    xorq    %r11, %r11              # rev = 0
    movq    %r8, %rax               # bit count
    testq   %rax, %rax
    jz      .Lbit_done
.Lbit_loop:
    shrq    $1, %r10
    adcq    %r11, %r11
    decq    %rax
    jnz     .Lbit_loop
.Lbit_done:
    movq    %r9, %rax
    shlq    $4, %rax
    vmovupd (%rdx,%rax), %xmm0
    movq    %r11, %rax
    shlq    $4, %rax
    vmovupd %xmm0, (%rcx,%rax)
    incq    %r9
    jmp     .Lbr_loop
.Lbr_done:

    # rdx = end of y (y + n*16)
    movq    %rdi, %rdx
    shlq    $4, %rdx
    addq    %rcx, %rdx

    # r10 = twiddle stride in bytes = (n/len)*16, start len=2 -> n*8
    movq    %rdi, %r10
    shlq    $3, %r10

    movq    $2, %r8                 # len = 2
.Lstage:
    cmpq    %rdi, %r8
    ja      .Ldone                  # len > n -> done
    movq    %r8, %rbx
    shlq    $3, %rbx                # half_bytes = (len/2)*16 = len*8
    movq    %rcx, %r11              # block pointer
.Lblock:
    cmpq    %rdx, %r11
    jae     .Lnext_stage
    movq    %r11, %rax              # inner pointer
    movq    %rsi, %r9               # twiddle pointer
    leaq    (%r11,%rbx), %r12       # inner end
.Linner:
    vmovupd   (%rax,%rbx), %xmm0        # v = (a, b)
    vmovddup  (%r9), %xmm1              # (c, c)
    vmovddup  8(%r9), %xmm2             # (d, d)
    vmulpd    %xmm1, %xmm0, %xmm3       # (ac, bc)
    vpermilpd $1, %xmm0, %xmm4          # (b, a)
    vmulpd    %xmm2, %xmm4, %xmm4       # (bd, ad)
    vaddsubpd %xmm4, %xmm3, %xmm3       # (ac-bd, bc+ad) = t
    vmovupd   (%rax), %xmm5             # u
    vaddpd    %xmm3, %xmm5, %xmm6       # u + t
    vsubpd    %xmm3, %xmm5, %xmm7       # u - t
    vmovupd   %xmm6, (%rax)
    vmovupd   %xmm7, (%rax,%rbx)
    addq    $16, %rax
    addq    %r10, %r9
    cmpq    %r12, %rax
    jb      .Linner
    leaq    (%r11,%rbx,2), %r11     # next block
    jmp     .Lblock
.Lnext_stage:
    shlq    $1, %r8
    shrq    $1, %r10
    jmp     .Lstage

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
