    .text
    .globl sort8
    .type sort8, @function

sort8:
    movq    %rdi, %r8
    leaq    (%rsi, %rdi, 8), %r9
    movq    %rsi, %r10

.Lblock:
    vmovdqu (%r10), %ymm0

    # Op 0: (0,1)
    vpextrq $0, %ymm0, %rax
    vpextrq $1, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $0, %rax, %ymm0
    vpinsrq $1, %r11, %ymm0

    # Op 1: (2,3)
    vpextrq $2, %ymm0, %rax
    vpextrq $3, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $2, %rax, %ymm0
    vpinsrq $3, %r11, %ymm0

    # Op 2: (4,5)
    vpextrq $4, %ymm0, %rax
    vpextrq $5, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $4, %rax, %ymm0
    vpinsrq $5, %r11, %ymm0

    # Op 3: (6,7)
    vpextrq $6, %ymm0, %rax
    vpextrq $7, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $6, %rax, %ymm0
    vpinsrq $7, %r11, %ymm0

    # Op 4: (0,2)
    vpextrq $0, %ymm0, %rax
    vpextrq $2, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $0, %rax, %ymm0
    vpinsrq $2, %r11, %ymm0

    # Op 5: (1,3)
    vpextrq $1, %ymm0, %rax
    vpextrq $3, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $1, %rax, %ymm0
    vpinsrq $3, %r11, %ymm0

    # Op 6: (4,6)
    vpextrq $4, %ymm0, %rax
    vpextrq $6, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $4, %rax, %ymm0
    vpinsrq $6, %r11, %ymm0

    # Op 7: (5,7)
    vpextrq $5, %ymm0, %rax
    vpextrq $7, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $5, %rax, %ymm0
    vpinsrq $7, %r11, %ymm0

    # Op 8: (1,2)
    vpextrq $1, %ymm0, %rax
    vpextrq $2, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $1, %rax, %ymm0
    vpinsrq $2, %r11, %ymm0

    # Op 9: (5,6)
    vpextrq $5, %ymm0, %rax
    vpextrq $6, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $5, %rax, %ymm0
    vpinsrq $6, %r11, %ymm0

    # Op 10: (0,4)
    vpextrq $0, %ymm0, %rax
    vpextrq $4, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $0, %rax, %ymm0
    vpinsrq $4, %r11, %ymm0

    # Op 11: (3,7)
    vpextrq $3, %ymm0, %rax
    vpextrq $7, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $3, %rax, %ymm0
    vpinsrq $7, %r11, %ymm0

    # Op 12: (1,5)
    vpextrq $1, %ymm0, %rax
    vpextrq $5, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $1, %rax, %ymm0
    vpinsrq $5, %r11, %ymm0

    # Op 13: (2,6)
    vpextrq $2, %ymm0, %rax
    vpextrq $6, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $2, %rax, %ymm0
    vpinsrq $6, %r11, %ymm0

    # Op 14: (1,4)
    vpextrq $1, %ymm0, %rax
    vpextrq $4, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $1, %rax, %ymm0
    vpinsrq $4, %r11, %ymm0

    # Op 15: (3,6)
    vpextrq $3, %ymm0, %rax
    vpextrq $6, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $3, %rax, %ymm0
    vpinsrq $6, %r11, %ymm0

    # Op 16: (2,4)
    vpextrq $2, %ymm0, %rax
    vpextrq $4, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $2, %rax, %ymm0
    vpinsrq $4, %r11, %ymm0

    # Op 17: (3,5)
    vpextrq $3, %ymm0, %rax
    vpextrq $5, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $3, %rax, %ymm0
    vpinsrq $5, %r11, %ymm0

    # Op 18: (3,4)
    vpextrq $3, %ymm0, %rax
    vpextrq $4, %ymm0, %r11
    cmpq    %r11, %rax
    movq    %rax, %rcx
    cmovg   %r11, %rax
    cmovge  %rcx, %r11
    vpinsrq $3, %rax, %ymm0
    vpinsrq $4, %r11, %ymm0

    vmovdqu %ymm0, (%r10)

    addq    $64, %r10
    cmpq    %r9, %r10
    jne     .Lblock

    ret

    .size sort8, .-sort8
