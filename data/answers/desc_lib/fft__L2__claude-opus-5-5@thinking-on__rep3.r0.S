    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx

    # r8 = log2(n)
    bsrq    %rdi, %r8

    # ---- bit-reversal copy: y[rev(j)] = x[j] ----
    xorq    %r9, %r9                # j = 0
.Lbr_loop:
    cmpq    %rdi, %r9
    jae     .Lbr_done
    movq    %r9, %r11               # bits to reverse
    xorq    %r10, %r10              # rev = 0
    movq    %r8, %rax               # bit counter
.Lbit_loop:
    testq   %rax, %rax
    jz      .Lbit_done
    addq    %r10, %r10
    movq    %r11, %rbx
    andq    $1, %rbx
    orq     %rbx, %r10
    shrq    $1, %r11
    decq    %rax
    jmp     .Lbit_loop
.Lbit_done:
    movq    %r9, %r11
    shlq    $4, %r11
    movupd  (%rdx,%r11), %xmm0
    shlq    $4, %r10
    movupd  %xmm0, (%rcx,%r10)
    incq    %r9
    jmp     .Lbr_loop
.Lbr_done:

    # ---- butterfly stages ----
    movq    $1, %r9                 # half = 1
    movq    %rdi, %r10
    shrq    $1, %r10                # step = n/2
.Lstage:
    cmpq    %rdi, %r9
    jae     .Ldone
    movq    %r9, %rbx
    shlq    $4, %rbx                # half in bytes
    xorq    %r11, %r11              # i = 0
.Lgroup:
    cmpq    %rdi, %r11
    jae     .Lnext_stage
    xorq    %rax, %rax              # k = 0
.Lk_loop:
    cmpq    %r9, %rax
    jae     .Lnext_group
    # twiddle w = tw[k*step]
    movq    %rax, %rdx
    imulq   %r10, %rdx
    shlq    $4, %rdx
    movsd   (%rsi,%rdx), %xmm0      # wr
    movsd   8(%rsi,%rdx), %xmm1     # wi
    # p = (i+k)*16, q = p + half*16
    leaq    (%r11,%rax), %r8
    shlq    $4, %r8
    leaq    (%r8,%rbx), %rdx
    movsd   (%rcx,%r8), %xmm2       # ur
    movsd   8(%rcx,%r8), %xmm3      # ui
    movsd   (%rcx,%rdx), %xmm4      # vr
    movsd   8(%rcx,%rdx), %xmm5     # vi
    # t = v * w
    movapd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6            # vr*wr
    movapd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7            # vi*wi
    subsd   %xmm7, %xmm6            # tr
    mulsd   %xmm1, %xmm4            # vr*wi
    mulsd   %xmm0, %xmm5            # vi*wr
    addsd   %xmm5, %xmm4            # ti
    # u + t, u - t
    movapd  %xmm2, %xmm8
    addsd   %xmm6, %xmm8
    subsd   %xmm6, %xmm2
    movapd  %xmm3, %xmm9
    addsd   %xmm4, %xmm9
    subsd   %xmm4, %xmm3
    movsd   %xmm8, (%rcx,%r8)
    movsd   %xmm9, 8(%rcx,%r8)
    movsd   %xmm2, (%rcx,%rdx)
    movsd   %xmm3, 8(%rcx,%rdx)
    incq    %rax
    jmp     .Lk_loop
.Lnext_group:
    addq    %r9, %r11
    addq    %r9, %r11               # i += 2*half
    jmp     .Lgroup
.Lnext_stage:
    addq    %r9, %r9                # half *= 2
    shrq    $1, %r10                # step /= 2
    jmp     .Lstage
.Ldone:
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
