    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi=n, rsi=tw, rdx=x, rcx=y
fft:
    cmpq    $1, %rdi
    jne     1f
    movups  (%rdx), %xmm0
    movups  %xmm0, (%rcx)
    ret
1:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    bsfq    %rdi, %r8            # log2(n)
    xorq    %r9, %r9             # i
.Lbr_i:
    movq    %r9, %r10            # t = i
    xorq    %r11, %r11           # r = 0
    movq    %r8, %rax            # bit count
.Lbr_b:
    addq    %r11, %r11
    movq    %r10, %rbx
    andq    $1, %rbx
    orq     %rbx, %r11
    shrq    $1, %r10
    decq    %rax
    jnz     .Lbr_b
    movq    %r9, %rbx
    shlq    $4, %rbx
    movups  (%rdx,%rbx), %xmm0
    shlq    $4, %r11
    movups  %xmm0, (%rcx,%r11)
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lbr_i

    movq    %rdi, %rdx
    shlq    $4, %rdx             # total bytes
    movq    %rdi, %r10
    shlq    $3, %r10             # twiddle stride in bytes (n/2*16)
    movq    $2, %r8              # len
.Lstage:
    movq    %r8, %r9
    shlq    $3, %r9              # half in bytes
    xorq    %r11, %r11           # base byte offset
.Lbase:
    leaq    (%rcx,%r11), %r12
    leaq    (%r12,%r9), %r13
    xorq    %rax, %rax
    xorq    %rbx, %rbx
.Lk:
    movupd  (%rsi,%rbx), %xmm0       # (wr, wi)
    movapd  %xmm0, %xmm1
    shufpd  $1, %xmm1, %xmm1         # (wi, wr)
    movupd  (%r13,%rax), %xmm2       # v
    movapd  %xmm2, %xmm3
    unpckhpd %xmm3, %xmm3            # (vi, vi)
    unpcklpd %xmm2, %xmm2            # (vr, vr)
    mulpd   %xmm0, %xmm2             # (vr*wr, vr*wi)
    mulpd   %xmm1, %xmm3             # (vi*wi, vi*wr)
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm2             # low = vr*wr - vi*wi
    addpd   %xmm3, %xmm4             # high = vr*wi + vi*wr
    movsd   %xmm2, %xmm4             # t = (re, im)
    movupd  (%r12,%rax), %xmm5       # u
    movapd  %xmm5, %xmm6
    addpd   %xmm4, %xmm5
    subpd   %xmm4, %xmm6
    movupd  %xmm5, (%r12,%rax)
    movupd  %xmm6, (%r13,%rax)
    addq    $16, %rax
    addq    %r10, %rbx
    cmpq    %r9, %rax
    jb      .Lk
    leaq    (%r11,%r9,2), %r11
    cmpq    %rdx, %r11
    jb      .Lbase
    shlq    $1, %r8
    shrq    $1, %r10
    cmpq    %rdi, %r8
    jbe     .Lstage

    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
