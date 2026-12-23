    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10            # r
    xorq    %rax, %rax
    pxor    %xmm0, %xmm0
1:  movsd   %xmm0, (%rcx,%rax,8)     # s[j] = 0
    incq    %rax
    cmpq    %rdi, %rax
    jl      1b
    xorq    %r11, %r11               # i = 0
2:  cmpq    %rsi, %r11
    jge     4f
    movsd   (%r10,%r11,8), %xmm1     # r[i]
    pxor    %xmm2, %xmm2             # q accumulator
    xorq    %rax, %rax
3:  movsd   (%rdx,%rax,8), %xmm3     # A[i*m+j]
    movapd  %xmm3, %xmm4
    mulsd   %xmm1, %xmm3
    addsd   (%rcx,%rax,8), %xmm3
    movsd   %xmm3, (%rcx,%rax,8)     # s[j] += A*r[i]
    mulsd   (%r9,%rax,8), %xmm4
    addsd   %xmm4, %xmm2             # acc += A*p[j]
    incq    %rax
    cmpq    %rdi, %rax
    jl      3b
    movsd   %xmm2, (%r8,%r11,8)      # q[i] = acc
    leaq    (%rdx,%rdi,8), %rdx      # next row
    incq    %r11
    jmp     2b
4:  ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
