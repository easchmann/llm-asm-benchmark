.text
.globl gesummv
.type gesummv, @function
.size gesummv, .-gesummv

gesummv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # 5 pushes = 40 bytes; 8th arg (y) is at 48(%rsp)

    vmovsd  %rsi, %xmm0        # alpha
    vmovsd  %rdx, %xmm1        # beta

    movq    %rdi, %r12        # r12 = n
    movq    %rcx, %r13        # r13 = A (row pointer)
    movq    %r8,  %r14        # r14 = B (row pointer)
    movq    %r9,  %r15        # r15 = tmp (element pointer)
    movq    %r10, %rbx        # rbx = x (base pointer)
    movq    48(%rsp), %r11    # r11 = y (element pointer)

    # r10 = n * 8 (row stride in bytes)
    movq    %r12, %r10
    salq    $3, %r10

    # rax = outer loop counter
    movq    %r12, %rax

outer_loop:
    testq   %rax, %rax
    je      done

    decq    %rax

    # Zero 256-bit accumulators
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Set up inner loop pointers
    movq    %r13, %rcx        # rcx -> A row
    movq    %r14, %r8         # r8  -> B row
    movq    %rbx, %rsi        # rsi -> x
    movq    %r12, %r9
    shrq    $3, %r9           # r9 = n / 8

inner_vec:
    testq   %r9, %r9
    je      inner_tail

    vmovupd %ymm4, (%rcx)
    vmovupd %ymm5, (%r8)
    vmulpd  (%rsi), %ymm4, %ymm4
    vmulpd  (%rsi), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $64, %rcx
    addq    $64, %r8
    addq    $64, %rsi
    decq    %r9
    jmp     inner_vec

inner_tail:
    movq    %r12, %r9
    andq    $7, %r9           # r9 = n % 8

inner_scalar:
    testq   %r9, %r9
    je      inner_done

    vmovsd  %xmm4, (%rcx)
    vmulsd  (%rsi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  %xmm5, (%r8)
    vmulsd  (%rsi), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    addq    $8, %rcx
    addq    $8, %r8
    addq    $8, %rsi
    decq    %r9
    jmp     inner_scalar

inner_done:
    # Horizontal sum of ymm2 (A·x) -> xmm4[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm4
    movhlps %xmm4, %xmm5
    addpd   %xmm5, %xmm4
    shufpd  $0x44, %xmm4, %xmm5
    addsd   %xmm5, %xmm4

    # Horizontal sum of ymm3 (B·x) -> xmm6[0]
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm6
    movhlps %xmm6, %xmm7
    addpd   %xmm7, %xmm6
    shufpd  $0x44, %xmm6, %xmm7
    addsd   %xmm7, %xmm6

    # Store tmp[i]
    movsd   %xmm4, (%r15)

    # y[i] = alpha * tmp[i] + beta * (B·x)
    mulsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r11)

    # Advance pointers to next row
    addq    %r10, %r13
    addq    %r10, %r14
    addq    $8, %r15
    addq    $8, %r11

    jmp     outer_loop

done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
