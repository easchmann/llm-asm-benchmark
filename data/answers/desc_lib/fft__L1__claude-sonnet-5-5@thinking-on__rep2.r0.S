    .text
    .globl fft
    .type fft, @function
fft:
    cmpq $1, %rdi
    jne 1f
    movupd (%rdx), %xmm0
    movupd %xmm0, (%rcx)
    ret
1:
    # rdi=n, rsi=tw, rdx=x, rcx=y
    movq %rdi, %r11          # r11 = n
    shlq $1, %rdi            # rdi = 2n (loop bound in doubles)
    leaq -1(%rdi), %rax      # rax = 2n-1 mask
    xorl %r8d, %r8d          # r8 = 2k
.Lk:
    xorpd %xmm0, %xmm0
    xorl %r9d, %r9d          # r9 = 2j
    xorl %r10d, %r10d        # r10 = 2*(j*k mod n)
.Lj:
    movddup (%rdx,%r9,8), %xmm4     # (a,a)
    movddup 8(%rdx,%r9,8), %xmm5    # (b,b)
    cmpq %r11, %r10
    jae .Lneg
    movupd (%rsi,%r10,8), %xmm2     # (c,d)
    movapd %xmm2, %xmm6
    shufpd $1, %xmm6, %xmm6         # (d,c)
    mulpd %xmm2, %xmm4
    mulpd %xmm6, %xmm5
    addsubpd %xmm5, %xmm4
    addpd %xmm4, %xmm0
    jmp .Lnext
.Lneg:
    subq %r11, %r10                 # r10 -= n
    movupd (%rsi,%r10,8), %xmm2     # (c,d) = tw[idx-n/2]
    addq %r11, %r10                 # restore
    movapd %xmm2, %xmm6
    shufpd $1, %xmm6, %xmm6
    mulpd %xmm2, %xmm4
    mulpd %xmm6, %xmm5
    addsubpd %xmm5, %xmm4
    subpd %xmm4, %xmm0              # subtract: multiply by -w
.Lnext:
    addq $2, %r9
    addq %r8, %r10
    andq %rax, %r10
    cmpq %rdi, %r9
    jb .Lj
    movupd %xmm0, (%rcx,%r8,8)
    addq $2, %r8
    cmpq %rdi, %r8
    jb .Lk
    ret
    .size fft, .-fft
