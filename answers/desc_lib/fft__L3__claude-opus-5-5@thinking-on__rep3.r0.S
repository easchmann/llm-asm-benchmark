    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12

    # bits = log2(n)
    bsrq    %rdi, %r8               # r8 = log2(n) (n >= 1)

    # ---- bit-reversal permutation copy: y[rev(j)] = x[j] ----
    xorq    %r10, %r10              # j = 0
.Lbr_loop:
    movq    %r10, %r11              # t = j
    xorq    %rax, %rax              # rev = 0
    movq    %r8, %r9                # count = bits
    testq   %r9, %r9
    jz      .Lbr_done_rev
.Lbr_bits:
    movq    %r11, %rbx
    andq    $1, %rbx
    shlq    $1, %rax
    orq     %rbx, %rax
    shrq    $1, %r11
    decq    %r9
    jnz     .Lbr_bits
.Lbr_done_rev:
    movq    %r10, %rbx
    shlq    $4, %rbx                # j*16
    vmovupd (%rdx,%rbx), %xmm0
    shlq    $4, %rax                # rev*16
    vmovupd %xmm0, (%rcx,%rax)
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lbr_loop

    # ---- butterfly stages ----
    movq    $1, %r8                 # half = 1
    movq    %rdi, %r9
    shrq    $1, %r9                 # step = n/2
.Lstage:
    cmpq    %rdi, %r8
    jae     .Ldone
    movq    %r8, %rbx
    shlq    $4, %rbx                # half*16 bytes
    movq    %r9, %r12
    shlq    $4, %r12                # step*16 bytes (tw stride)
    movq    %rcx, %rdx              # p = y
    xorq    %r10, %r10              # i = 0
.Lgroup:
    xorq    %r11, %r11              # k = 0
    xorq    %rax, %rax              # tw byte offset = 0
.Linner:
    vmovddup (%rsi,%rax), %xmm0     # (c, c)
    vmovddup 8(%rsi,%rax), %xmm1    # (d, d)
    vmovupd  (%rdx,%rbx), %xmm2     # v = (a, b)
    vpermilpd $1, %xmm2, %xmm3      # (b, a)
    vmulpd   %xmm0, %xmm2, %xmm2    # (ac, bc)
    vmulpd   %xmm1, %xmm3, %xmm3    # (bd, ad)
    vaddsubpd %xmm3, %xmm2, %xmm2   # (ac-bd, bc+ad)
    vmovupd  (%rdx), %xmm4          # u
    vaddpd   %xmm2, %xmm4, %xmm5    # u + v
    vsubpd   %xmm2, %xmm4, %xmm4    # u - v
    vmovupd  %xmm5, (%rdx)
    vmovupd  %xmm4, (%rdx,%rbx)
    addq     $16, %rdx
    addq     %r12, %rax
    incq     %r11
    cmpq     %r8, %r11
    jb       .Linner

    addq    %rbx, %rdx              # skip second half of group
    leaq    (%r10,%r8,2), %r10      # i += 2*half
    cmpq    %rdi, %r10
    jb      .Lgroup

    shlq    $1, %r8                 # half *= 2
    shrq    $1, %r9                 # step /= 2
    jmp     .Lstage

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft

    .section .note.GNU-stack,"",@progbits
