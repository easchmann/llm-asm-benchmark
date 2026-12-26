    .text
    .globl bicg
    .type bicg, @function
# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
bicg:
    movq    8(%rsp), %rax          # r
    pxor    %xmm2, %xmm2
    xorl    %r11d, %r11d
1:  movsd   %xmm2, (%rcx,%r11,8)   # s[j] = 0
    incq    %r11
    cmpq    %rdi, %r11
    jb      1b

    xorl    %r10d, %r10d           # i = 0
2:  movsd   (%rax,%r10,8), %xmm0   # r[i]
    pxor    %xmm1, %xmm1           # acc = 0
    xorl    %r11d, %r11d           # j = 0
3:  movsd   (%rdx,%r11,8), %xmm3   # A[i*m+j]
    movapd  %xmm3, %xmm4
    mulsd   %xmm0, %xmm3
    addsd   (%rcx,%r11,8), %xmm3
    movsd   %xmm3, (%rcx,%r11,8)   # s[j] += A*r[i]
    mulsd   (%r9,%r11,8), %xmm4
    addsd   %xmm4, %xmm1           # acc += A*p[j]
    incq    %r11
    cmpq    %rdi, %r11
    jb      3b
    movsd   %xmm1, (%r8,%r10,8)    # q[i] = acc
    leaq    (%rdx,%rdi,8), %rdx    # next row
    incq    %r10
    cmpq    %rsi, %r10
    jb      2b
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
