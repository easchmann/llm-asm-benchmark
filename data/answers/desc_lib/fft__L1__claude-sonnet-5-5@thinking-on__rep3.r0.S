    .text
    .globl fft
    .type fft, @function
fft:
    cmpq    $1, %rdi
    jne     .Lgen
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    ret
.Lgen:
    movq    %rdi, %rax
    shlq    $3, %rax            # rax = 8n = (n/2)*16 bytes
    shlq    $4, %rdi            # rdi = 16n
    leaq    -16(%rdi), %r11     # mask in bytes = (n-1)*16
    movq    $0x8000000000000000, %r10
    movq    %r10, %xmm7
    unpcklpd %xmm7, %xmm7       # sign mask for both lanes
    xorl    %r8d, %r8d          # k*16
.Lk:
    xorpd   %xmm0, %xmm0
    xorl    %r9d, %r9d          # j*16
    xorl    %r10d, %r10d        # (j*k mod n)*16
.Lj:
    movupd  (%rdx,%r9), %xmm2
    cmpq    %rax, %r10
    jae     .Lneg
    movupd  (%rsi,%r10), %xmm3
    jmp     .Lhave
.Lneg:
    subq    %rax, %r10
    movupd  (%rsi,%r10), %xmm3
    xorpd   %xmm7, %xmm3
    addq    %rax, %r10
.Lhave:
    movapd  %xmm2, %xmm4
    unpcklpd %xmm4, %xmm4       # (xr, xr)
    unpckhpd %xmm2, %xmm2       # (xi, xi)
    mulpd   %xmm3, %xmm4        # (xr*wr, xr*wi)
    shufpd  $1, %xmm3, %xmm3    # (wi, wr)
    mulpd   %xmm3, %xmm2        # (xi*wi, xi*wr)
    addsubpd %xmm2, %xmm4       # (xr*wr - xi*wi, xr*wi + xi*wr)
    addpd   %xmm4, %xmm0
    addq    $16, %r9
    addq    %r8, %r10
    andq    %r11, %r10
    cmpq    %rdi, %r9
    jb      .Lj
    movupd  %xmm0, (%rcx,%r8)
    addq    $16, %r8
    cmpq    %rdi, %r8
    jb      .Lk
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
