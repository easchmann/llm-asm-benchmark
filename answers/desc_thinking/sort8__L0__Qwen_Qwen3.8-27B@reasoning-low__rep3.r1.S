    .text
    .globl sort8
    .type sort8, @function

sort8:
    movq    %rdi, %r8               # r8 = n
    leaq    (%rsi, %rdi, 8), %r9   # r9 = a + n*8 (end pointer)
    movq    %rsi, %r10             # r10 = current pointer

.Lblock:
    movdqu  (%r10), %xmm0           # load positions 0-3
    movdqu  32(%r10), %xmm1        # load positions 4-7

    # Op 0: (0,1) XMM0 lanes 0,1
    vpextrq $0, %xmm0, %rax
    vpextrq $1, %xmm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $0, %rax, %xmm0, %xmm0
    vinsertq $1, %r11, %xmm0, %xmm0

    # Op 1: (2,3) XMM0 lanes 2,3
    vpextrq $2, %xmm0, %rax
    vpextrq $3, %xmm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $2, %rax, %xmm0, %xmm0
    vinsertq $3, %r11, %xmm0, %xmm0

    # Op 2: (4,5) XMM1 lanes 0,1
    vpextrq $0, %xmm1, %rax
    vpextrq $1, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $0, %rax, %xmm1, %xmm1
    vinsertq $1, %r11, %xmm1, %xmm1

    # Op 3: (6,7) XMM1 lanes 2,3
    vpextrq $2, %xmm1, %rax
    vpextrq $3, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $2, %rax, %xmm1, %xmm1
    vinsertq $3, %r11, %xmm1, %xmm1

    # Op 4: (0,2) XMM0 lanes 0,2
    vpextrq $0, %xmm0, %rax
    vpextrq $2, %xmm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $0, %rax, %xmm0, %xmm0
    vinsertq $2, %r11, %xmm0, %xmm0

    # Op 5: (1,3) XMM0 lanes 1,3
    vpextrq $1, %xmm0, %rax
    vpextrq $3, %xmm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $1, %rax, %xmm0, %xmm0
    vinsertq $3, %r11, %xmm0, %xmm0

    # Op 6: (4,6) XMM1 lanes 0,2
    vpextrq $0, %xmm1, %rax
    vpextrq $2, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $0, %rax, %xmm1, %xmm1
    vinsertq $2, %r11, %xmm1, %xmm1

    # Op 7: (5,7) XMM1 lanes 1,3
    vpextrq $1, %xmm1, %rax
    vpextrq $3, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $1, %rax, %xmm1, %xmm1
    vinsertq $3, %r11, %xmm1, %xmm1

    # Op 8: (1,2) XMM0 lanes 1,2
    vpextrq $1, %xmm0, %rax
    vpextrq $2, %xmm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $1, %rax, %xmm0, %xmm0
    vinsertq $2, %r11, %xmm0, %xmm0

    # Op 9: (5,6) XMM1 lanes 1,2
    vpextrq $1, %xmm1, %rax
    vpextrq $2, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $1, %rax, %xmm1, %xmm1
    vinsertq $2, %r11, %xmm1, %xmm1

    # Op 10: (0,4) XMM0 lane 0, XMM1 lane 0
    vpextrq $0, %xmm0, %rax
    vpextrq $0, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $0, %rax, %xmm0, %xmm0
    vinsertq $0, %r11, %xmm1, %xmm1

    # Op 11: (3,7) XMM0 lane 3, XMM1 lane 3
    vpextrq $3, %xmm0, %rax
    vpextrq $3, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $3, %rax, %xmm0, %xmm0
    vinsertq $3, %r11, %xmm1, %xmm1

    # Op 12: (1,5) XMM0 lane 1, XMM1 lane 1
    vpextrq $1, %xmm0, %rax
    vpextrq $1, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $1, %rax, %xmm0, %xmm0
    vinsertq $1, %r11, %xmm1, %xmm1

    # Op 13: (2,6) XMM0 lane 2, XMM1 lane 2
    vpextrq $2, %xmm0, %rax
    vpextrq $2, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $2, %rax, %xmm0, %xmm0
    vinsertq $2, %r11, %xmm1, %xmm1

    # Op 14: (1,4) XMM0 lane 1, XMM1 lane 0
    vpextrq $1, %xmm0, %rax
    vpextrq $0, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $1, %rax, %xmm0, %xmm0
    vinsertq $0, %r11, %xmm1, %xmm1

    # Op 15: (3,6) XMM0 lane 3, XMM1 lane 2
    vpextrq $3, %xmm0, %rax
    vpextrq $2, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $3, %rax, %xmm0, %xmm0
    vinsertq $2, %r11, %xmm1, %xmm1

    # Op 16: (2,4) XMM0 lane 2, XMM1 lane 0
    vpextrq $2, %xmm0, %rax
    vpextrq $0, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $2, %rax, %xmm0, %xmm0
    vinsertq $0, %r11, %xmm1, %xmm1

    # Op 17: (3,5) XMM0 lane 3, XMM1 lane 1
    vpextrq $3, %xmm0, %rax
    vpextrq $1, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $3, %rax, %xmm0, %xmm0
    vinsertq $1, %r11, %xmm1, %xmm1

    # Op 18: (3,4) XMM0 lane 3, XMM1 lane 0
    vpextrq $3, %xmm0, %rax
    vpextrq $0, %xmm1, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vinsertq $3, %rax, %xmm0, %xmm0
    vinsertq $0, %r11, %xmm1, %xmm1

    movdqu  %xmm0, (%r10)
    movdqu  %xmm1, 32(%r10)

    addq    $64, %r10
    cmpq    %r9, %r10
    jne     .Lblock

    ret

    .size sort8, .-sort8
