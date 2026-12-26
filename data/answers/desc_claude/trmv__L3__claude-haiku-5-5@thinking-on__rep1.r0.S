    .text
    .globl trmv
    .type  trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y
# y[i] = sum_{j=0..i} L[i*n + j] * x[j]

trmv:
    test    %rdi, %rdi
    jle     .Lret

    mov     %rdi, %r9               # r9  = n (preserved)
    xor     %r8d, %r8d              # r8  = i = 0

.Lrow:
    mov     %r8, %rax
    imul    %r9, %rax               # rax = i*n
    lea     (%rsi,%rax,8), %r10     # r10 = &L[i*n]
    lea     1(%r8), %r11            # r11 = count = i+1

    xorpd   %xmm0, %xmm0            # accumulator 0
    xorpd   %xmm1, %xmm1            # accumulator 1
    xor     %eax, %eax              # rax = j = 0

    # Main loop: 4 elements per iteration
.Lvec4:
    lea     4(%rax), %rdi           # rdi is free (n is kept in r9)
    cmp     %r11, %rdi
    ja      .Lvec2                  # j+4 > count -> stop
    movupd  (%r10,%rax,8), %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    movupd  16(%r10,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    add     $4, %rax
    jmp     .Lvec4

    # Optional 2-element step
.Lvec2:
    lea     2(%rax), %rdi
    cmp     %r11, %rdi
    ja      .Lscalar
    movupd  (%r10,%rax,8), %xmm2
    movupd  (%rdx,%rax,8), %xmm3
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    add     $2, %rax

    # Scalar tail
.Lscalar:
    cmp     %r11, %rax
    jae     .Lreduce
    movsd   (%r10,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    jmp     .Lscalar

    # Horizontal reduction and store
.Lreduce:
    addpd   %xmm1, %xmm0            # xmm0 = (a0+b0, a1+b1)
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           # low lane of xmm1 = high lane of xmm0
    addsd   %xmm1, %xmm0            # xmm0[0] = total
    movsd   %xmm0, (%rcx,%r8,8)     # y[i] = total

    inc     %r8
    cmp     %r9, %r8
    jb      .Lrow

.Lret:
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
