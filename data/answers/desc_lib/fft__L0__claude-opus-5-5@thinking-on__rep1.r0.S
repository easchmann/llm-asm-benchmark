# void fft(long n, const double *tw, const double *x, double *y)
# Arguments: rdi = n, rsi = tw, rdx = x, rcx = y
# Each complex number is 16 bytes (real part, then imaginary part).

    .text
    .globl  fft
    .type   fft, @function
fft:
    pushq   %rbx
    pushq   %r12

    # ---- Bit-reversal permutation copy ----
    bsfq    %rdi, %r8               # r8 = bits = log2(n), since n is a power of 2
    xorq    %r9, %r9                # r9 = i
.Lperm:
    movq    %r9, %r10               # r10 = t = i
    xorq    %r11, %r11              # r11 = r = 0
    movq    %r8, %rax               # rax = bit counter
    testq   %rax, %rax
    jz      .Lstore
.Lrev:
    shrq    $1, %r10                # low bit of t -> CF
    adcq    %r11, %r11              # r = 2*r + CF
    decq    %rax
    jnz     .Lrev
.Lstore:
    shlq    $4, %r11                # r * 16 bytes
    movq    %r9, %rax
    shlq    $4, %rax                # i * 16 bytes
    vmovupd (%rdx,%rax), %xmm0
    vmovupd %xmm0, (%rcx,%r11)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lperm

    # ---- Butterfly stages ----
    movq    $2, %r8                 # r8 = len
.Llen:
    cmpq    %rdi, %r8
    ja      .Ldone
    movq    %r8, %r9
    shlq    $3, %r9                 # r9 = half * 16 bytes = len * 8
    movq    %rdi, %rax
    xorl    %edx, %edx
    divq    %r8                     # rax = step = n / len
    movq    %rax, %r10
    shlq    $4, %r10                # r10 = step * 16 bytes (twiddle stride)
    movq    %rdi, %rdx
    shlq    $4, %rdx
    addq    %rcx, %rdx              # rdx = end of y
    movq    %rcx, %r11              # r11 = pointer to block s
.Ls:
    cmpq    %rdx, %r11
    jae     .Lnextlen
    leaq    (%r11,%r9), %r12        # r12 = start of second half of block
    xorq    %rax, %rax              # rax = j * 16
    movq    %rsi, %rbx              # rbx = &tw[2*j*step]
.Lj:
    vmovddup (%rbx), %xmm1          # (wr, wr)
    vmovddup 8(%rbx), %xmm2         # (wi, wi)
    vmovupd (%r11,%rax), %xmm3      # a = (a0, a1)
    vmovupd (%r12,%rax), %xmm4      # b = (b0, b1)
    vmulpd  %xmm4, %xmm1, %xmm5     # (wr*b0, wr*b1)
    vpermilpd $1, %xmm4, %xmm6      # (b1, b0)
    vmulpd  %xmm6, %xmm2, %xmm6     # (wi*b1, wi*b0)
    vaddsubpd %xmm6, %xmm5, %xmm5   # (tr, ti) = (wr*b0 - wi*b1, wr*b1 + wi*b0)
    vsubpd  %xmm5, %xmm3, %xmm7     # a - t
    vaddpd  %xmm5, %xmm3, %xmm3     # a + t
    vmovupd %xmm7, (%r12,%rax)      # store to b
    vmovupd %xmm3, (%r11,%rax)      # store to a
    addq    %r10, %rbx
    addq    $16, %rax
    cmpq    %r9, %rax
    jb      .Lj
    addq    %r9, %r11
    addq    %r9, %r11               # advance by len * 16 bytes
    jmp     .Ls
.Lnextlen:
    shlq    $1, %r8                 # len *= 2
    jmp     .Llen

.Ldone:
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
