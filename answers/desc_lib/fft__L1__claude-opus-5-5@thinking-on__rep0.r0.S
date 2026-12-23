    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx

    # ---- bit-reversal copy: y[rev(i)] = x[i] ----
    xorq    %r8, %r8            # i
    xorq    %r9, %r9            # j = rev(i)
.Lbr_loop:
    movq    %r8, %r10
    shlq    $4, %r10
    vmovupd (%rdx,%r10), %xmm0
    movq    %r9, %r10
    shlq    $4, %r10
    vmovupd %xmm0, (%rcx,%r10)
    # increment j in reversed order
    movq    %rdi, %r11
    shrq    $1, %r11            # bit = n >> 1
.Lbr_inc:
    testq   %r11, %r9
    jz      .Lbr_set
    xorq    %r11, %r9
    shrq    $1, %r11
    jmp     .Lbr_inc
.Lbr_set:
    orq     %r11, %r9
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lbr_loop

    # ---- butterfly stages ----
    movq    $2, %r8             # len
    movq    %rdi, %r10
    shrq    $1, %r10            # step = n / len
.Lstage:
    cmpq    %rdi, %r8
    jg      .Ldone
    movq    %r8, %r9
    shrq    $1, %r9             # half
    movq    %r9, %rbx
    shlq    $4, %rbx            # half * 16 bytes

    xorq    %r11, %r11          # k
.Lk_loop:
    movq    %r11, %rax
    imulq   %r10, %rax          # k * step
    shlq    $4, %rax
    vmovsd  (%rsi,%rax), %xmm2  # wr
    vmovsd  8(%rsi,%rax), %xmm3 # wi

    xorq    %rdx, %rdx          # i (block start)
.Li_loop:
    leaq    (%rdx,%r11), %rax
    shlq    $4, %rax
    addq    %rcx, %rax          # &y[i+k]

    vmovsd  (%rax), %xmm4       # ur
    vmovsd  8(%rax), %xmm5      # ui
    vmovsd  (%rax,%rbx), %xmm6  # vr
    vmovsd  8(%rax,%rbx), %xmm7 # vi

    vmulsd  %xmm2, %xmm6, %xmm8     # vr*wr
    vmulsd  %xmm3, %xmm7, %xmm9     # vi*wi
    vsubsd  %xmm9, %xmm8, %xmm8     # tr
    vmulsd  %xmm3, %xmm6, %xmm10    # vr*wi
    vmulsd  %xmm2, %xmm7, %xmm11    # vi*wr
    vaddsd  %xmm11, %xmm10, %xmm10  # ti

    vaddsd  %xmm8, %xmm4, %xmm12
    vaddsd  %xmm10, %xmm5, %xmm13
    vsubsd  %xmm8, %xmm4, %xmm14
    vsubsd  %xmm10, %xmm5, %xmm15

    vmovsd  %xmm12, (%rax)
    vmovsd  %xmm13, 8(%rax)
    vmovsd  %xmm14, (%rax,%rbx)
    vmovsd  %xmm15, 8(%rax,%rbx)

    addq    %r8, %rdx
    cmpq    %rdi, %rdx
    jl      .Li_loop

    incq    %r11
    cmpq    %r9, %r11
    jl      .Lk_loop

    shlq    $1, %r8
    shrq    $1, %r10
    jmp     .Lstage

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
