    .text
    .globl sort8
    .type sort8, @function

sort8:
    movq    %rdi, %r12              # r12 = n
    leaq    (%rsi, %r12, 8), %r13  # r13 = a + n*8 (end pointer)

.Lblock:
    vmovdqu (%rsi), %ymm0           # load positions 0-3
    vmovdqu 32(%rsi), %ymm1        # load positions 4-7

    # Op 0: (0,1) YMM0 lanes 0,1
    vpextrq $0, %ymm0, %rax
    vpextrq $1, %ymm0, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $0, %rax, %ymm0
    vinsertq $1, %rbx, %ymm0

    # Op 1: (2,3) YMM0 lanes 2,3
    vpextrq $2, %ymm0, %rax
    vpextrq $3, %ymm0, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $2, %rax, %ymm0
    vinsertq $3, %rbx, %ymm0

    # Op 2: (4,5) YMM1 lanes 0,1
    vpextrq $0, %ymm1, %rax
    vpextrq $1, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $0, %rax, %ymm1
    vinsertq $1, %rbx, %ymm1

    # Op 3: (6,7) YMM1 lanes 2,3
    vpextrq $2, %ymm1, %rax
    vpextrq $3, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $2, %rax, %ymm1
    vinsertq $3, %rbx, %ymm1

    # Op 4: (0,2) YMM0 lanes 0,2
    vpextrq $0, %ymm0, %rax
    vpextrq $2, %ymm0, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $0, %rax, %ymm0
    vinsertq $2, %rbx, %ymm0

    # Op 5: (1,3) YMM0 lanes 1,3
    vpextrq $1, %ymm0, %rax
    vpextrq $3, %ymm0, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $1, %rax, %ymm0
    vinsertq $3, %rbx, %ymm0

    # Op 6: (4,6) YMM1 lanes 0,2
    vpextrq $0, %ymm1, %rax
    vpextrq $2, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $0, %rax, %ymm1
    vinsertq $2, %rbx, %ymm1

    # Op 7: (5,7) YMM1 lanes 1,3
    vpextrq $1, %ymm1, %rax
    vpextrq $3, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $1, %rax, %ymm1
    vinsertq $3, %rbx, %ymm1

    # Op 8: (1,2) YMM0 lanes 1,2
    vpextrq $1, %ymm0, %rax
    vpextrq $2, %ymm0, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $1, %rax, %ymm0
    vinsertq $2, %rbx, %ymm0

    # Op 9: (5,6) YMM1 lanes 1,2
    vpextrq $1, %ymm1, %rax
    vpextrq $2, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $1, %rax, %ymm1
    vinsertq $2, %rbx, %ymm1

    # Op 10: (0,4) YMM0 lane 0, YMM1 lane 0
    vpextrq $0, %ymm0, %rax
    vpextrq $0, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $0, %rax, %ymm0
    vinsertq $0, %rbx, %ymm1

    # Op 11: (3,7) YMM0 lane 3, YMM1 lane 3
    vpextrq $3, %ymm0, %rax
    vpextrq $3, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $3, %rax, %ymm0
    vinsertq $3, %rbx, %ymm1

    # Op 12: (1,5) YMM0 lane 1, YMM1 lane 1
    vpextrq $1, %ymm0, %rax
    vpextrq $1, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $1, %rax, %ymm0
    vinsertq $1, %rbx, %ymm1

    # Op 13: (2,6) YMM0 lane 2, YMM1 lane 2
    vpextrq $2, %ymm0, %rax
    vpextrq $2, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $2, %rax, %ymm0
    vinsertq $2, %rbx, %ymm1

    # Op 14: (1,4) YMM0 lane 1, YMM1 lane 0
    vpextrq $1, %ymm0, %rax
    vpextrq $0, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $1, %rax, %ymm0
    vinsertq $0, %rbx, %ymm1

    # Op 15: (3,6) YMM0 lane 3, YMM1 lane 2
    vpextrq $3, %ymm0, %rax
    vpextrq $2, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $3, %rax, %ymm0
    vinsertq $2, %rbx, %ymm1

    # Op 16: (2,4) YMM0 lane 2, YMM1 lane 0
    vpextrq $2, %ymm0, %rax
    vpextrq $0, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $2, %rax, %ymm0
    vinsertq $0, %rbx, %ymm1

    # Op 17: (3,5) YMM0 lane 3, YMM1 lane 1
    vpextrq $3, %ymm0, %rax
    vpextrq $1, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $3, %rax, %ymm0
    vinsertq $1, %rbx, %ymm1

    # Op 18: (3,4) YMM0 lane 3, YMM1 lane 0
    vpextrq $3, %ymm0, %rax
    vpextrq $0, %ymm1, %rbx
    cmpq    %rbx, %rax
    movq    %rax, %rcx
    cmovg   %rbx, %rax
    cmovge  %rcx, %rbx
    vinsertq $3, %rax, %ymm0
    vinsertq $0, %rbx, %ymm1

    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi
    cmpq    %r13, %rsi
    jne     .Lblock

    vzeroupper
    ret

    .size sort8, .-sort8
