    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movl    %edi, %r11d         # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbx          # A

    vzeroupper

    # x1 computation
    xorl    %ecx, %ecx          # i = 0
    movq    %rbx, %r8           # r8 = A[i]

L_x1_loop:
    cmpq    %r11, %rcx
    jge     L_x1_done

    vpxor   %ymm2, %ymm2, %ymm2 # accum
    xorl    %edx, %edx          # j = 0

L_x1_vec:
    cmpq    $7, %r11
    jl      L_x1_scalar_loop
    vmovupd (%r8, %rdx, 8), %ymm0       
    vmovupd (%r14, %rdx, 8), %ymm1       
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $4, %rdx
    cmpq    %r11, %rdx
    jle     L_x1_vec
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
    # x2 computation (column-major, use scalar for simplicity/correctness as per n)
    movq    %rbx, %r8           # r8 = A[0][i]
    xorl    %ecx, %ecx          # i = 0

L_x2_outer:
    cmpq    %r11, %rcx
    jge     L_x2_done

    vmovsd  (%r13, %rcx, 8), %xmm3 # Load x2[i]
    xorl    %edx, %edx          # j = 0
    movq    %r8, %rsi           # rsi = &A[j][i]

L_x2_inner:
    cmpq    %r11, %rdx
    jge     L_x2_iter_done

    vmovsd  (%rsi), %xmm0       # A[j][i]
    vmulsd  (%r15, %rdx, 8), %xmm0, %xmm0 # * y_2[j]
    vaddsd  %xmm0, %xmm3, %xmm3
    addq    %r11, %rsi          # Advance to next row
    incq    %rdx
    cmpq    %r11, %rdx
    jl      L_x2_inner

L_x2_iter_done:
    vmovsd  %xmm3, (%r13, %rcx, 8)
    addq    $8, %r8             # Next column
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
    popq    %rbp
    ret
