    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx

    # ---- bit-reversal permutation copy: y[rev(j)] = x[j] ----
    bsfq    %rdi, %r8               # r8 = log2(n)
    xorl    %eax, %eax              # j = 0
.Lbr_loop:
    cmpq    %rdi, %rax
    jae     .Lbr_done
    movq    %rax, %r9               # t = j
    xorl    %r10d, %r10d            # rev = 0
    movq    %r8, %r11               # bit count
    testq   %r11, %r11
    jz      .Lbr_store
.Lbr_bit:
    addq    %r10, %r10              # rev <<= 1
    movq    %r9, %rbx
    andl    $1, %ebx
    orq     %rbx, %r10              # rev |= t & 1
    shrq    $1, %r9                 # t >>= 1
    decq    %r11
    jnz     .Lbr_bit
.Lbr_store:
    movq    %rax, %rbx
    shlq    $4, %rbx
    vmovupd (%rdx,%rbx), %xmm0
    shlq    $4, %r10
    vmovupd %xmm0, (%rcx,%r10)
    incq    %rax
    jmp     .Lbr_loop
.Lbr_done:

    # ---- butterflies ----
    movq    %rdi, %r8
    shlq    $4, %r8                 # r8 = n*16 (bytes)
    leaq    (%rcx,%r8), %rdi        # rdi = end of y
    movl    $16, %r9d               # r9 = half*16 (half = 1)
    movq    %r8, %r10
    shrq    $1, %r10                # r10 = step*16, step = n/2

.Lstage:
    cmpq    %r8, %r9                # while half < n
    jae     .Ldone
    movq    %rcx, %r11              # group pointer p = y
.Lgroup:
    cmpq    %rdi, %r11
    jae     .Lnext_stage
    movq    %r11, %rax              # q = p
    leaq    (%r11,%r9), %rbx        # inner end = p + half
    movq    %rsi, %rdx              # twiddle pointer
.Lbf:
    vmovupd   (%rax,%r9), %xmm1     # v = (a, b)
    vmovddup  (%rdx), %xmm2         # (c, c)
    vmovddup  8(%rdx), %xmm3        # (d, d)
    vmulpd    %xmm2, %xmm1, %xmm4   # (ac, bc)
    vpermilpd $1, %xmm1, %xmm5      # (b, a)
    vmulpd    %xmm3, %xmm5, %xmm5   # (bd, ad)
    vaddsubpd %xmm5, %xmm4, %xmm6   # (ac-bd, bc+ad) = v*w
    vmovupd   (%rax), %xmm0         # u
    vaddpd    %xmm6, %xmm0, %xmm7   # u + v*w
    vsubpd    %xmm6, %xmm0, %xmm8   # u - v*w
    vmovupd   %xmm7, (%rax)
    vmovupd   %xmm8, (%rax,%r9)
    addq    %r10, %rdx
    addq    $16, %rax
    cmpq    %rbx, %rax
    jb      .Lbf
    leaq    (%r11,%r9,2), %r11      # p += len
    jmp     .Lgroup
.Lnext_stage:
    addq    %r9, %r9                # half *= 2
    shrq    $1, %r10                # step /= 2
    jmp     .Lstage

.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
