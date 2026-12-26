    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Map arguments to callee-saved registers
    movl    %edi, %r11d         # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbx          # A

    vzeroupper

    # ------------- x1[i] += sum_j A[i][j] * y_1[j] -------------
    xorl    %ecx, %ecx          # i = 0
    movq    %rbx, %r8           # pointer to row i of A

L_x1_loop:
    cmpq    %r11, %rcx
    jge     L_x1_done

    vpxor   %ymm2, %ymm2, %ymm2
    xorl    %edx, %edx          # j = 0

L_x1_vec:
    cmpq    $7, %r11
    jl      L_x1_scalar_loop
    # ymm3 = A[i][j..j+3]
    vmovupd (%r8, %rdx, 8), %ymm3
    # ymm1 = y_1[j..j+3] (may overrun for j near end; handled by bound check below)
    vmovupd (%r14, %rdx, 8), %ymm1
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jle     L_x1_vec
    # Handle tail (n % 4) with unaligned loads that don't overrun
    cmpq    %r11, %rdx
    jge     L_x1_reduce
L_x1_tail:
    vmovsd  (%r8, %rdx, 8), %xmm0
    vmulsd  (%r14, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %rdx
    cmpq    %r11, %rdx
    jl      L_x1_tail
    jmp     L_x1_reduce

L_x1_scalar_loop:
    cmpq    %r11, %rdx
    jge     L_x1_reduce
    vmovsd  (%r8, %rdx, 8), %xmm0
    vmulsd  (%r14, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %rdx
    cmpq    %r11, %rdx
    jl      L_x1_scalar_loop

L_x1_reduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vpshufd $0x4E, %xmm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r12, %rcx, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12, %rcx, 8)

    leaq    (%r8, %r11, 8), %r8
    incq    %rcx
    cmpq    %r11, %rcx
    jl      L_x1_loop

L_x1_done:
    vzeroupper

    # ------------- x2[i] += sum_j A[j][i] * y_2[j] -------------
    xorl    %ecx, %ecx          # i = 0
    movq    %rbx, %r8           # pointer to column 0 of A (A[0][0])

L_x2_outer:
    cmpq    %r11, %rcx
    jge     L_x2_done

    vpxor   %ymm2, %ymm2, %ymm2
    xorl    %edx, %edx          # j = 0
    movq    %r8, %rsi           # pointer to A[j][i]

    cmpq    $7, %r11
    jl      L_x2_scalar

L_x2_vecloop:
    cmpq    %r11, %rdx
    jge     L_x2_reduce
    # Load 4 consecutive elements of column i at rows j..j+3 onto stack
    vmovsd  (%rsi), %xmm0
    leaq    (%rsi, %r11, 8), %rsi2
    vmovsd  (%rsi2), %xmm1
    leaq    (%rsi2, %r11, 8), %rsi3
    vmovsd  (%rsi3), %xmm2
    leaq    (%rsi3, %r11, 8), %rsi4
    vmovsd  (%rsi4), %xmm3
    # Use stack buffer to build vector
    vmovsd  %xmm0, -32(%rsp)
    vmovsd  %xmm1, -24(%rsp)
    vmovsd  %xmm2, -16(%rsp)
    vmovsd  %xmm3, -8(%rsp)
    vmovupd -32(%rsp), %ymm4
    # Load y_2[j..j+3]
    vmovupd (%r15, %rdx, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rdx
    leaq    (%rsi4, %r11, 8), %rsi
    cmpq    %r11, %rdx
    jl      L_x2_vecloop
    jmp     L_x2_reduce

L_x2_scalar:
    cmpq    %r11, %rdx
    jge     L_x2_reduce
    vmovsd  (%rsi), %xmm0
    vmulsd  (%r15, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    %r11, %rsi
    incq    %rdx
    cmpq    %r11, %rdx
    jl      L_x2_scalar

L_x2_reduce:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vpshufd $0x4E, %xmm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r13, %rcx, 8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13, %rcx, 8)

    addq    $8, %r8
    incq    %rcx
    cmpq    %r11, %rcx
    jl      L_x2_outer

L_x2_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
