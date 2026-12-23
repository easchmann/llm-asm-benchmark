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

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = A
    movq    %rdx, %r14        # r14 = B
    movq    %rcx, %r15        # r15 = tmp
    movq    %r9,  %rbx        # rbx = y
    movq    %r8,  %r10        # r10 = x

    # r11 = n * 8 (row stride in bytes)
    movq    %r12, %r11
    salq    $3, %r11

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
    movq    %r10, %rsi        # rsi -> x[0]
    movq    %r12, %rcx
    shrq    $2, %rcx          # rcx = n / 4

inner_vec:
    testq   %rcx, %rcx
    je      inner_tail

    vmovupd %ymm4, (%r13)
    vmovupd %ymm5, (%r14)
    vmulpd  (%rsi), %ymm4, %ymm4
    vmulpd  (%rsi), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $32, %r13
    addq    $32, %r14
    addq    $32, %rsi
    decq    %rcx
    jmp     inner_vec

inner_tail:
    movq    %r12, %rcx
    andq    $3, %rcx

inner_scalar:
    testq   %rcx, %rcx
    je      inner_done

    vmovsd  %xmm4, (%r13)
    vmulsd  (%rsi), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vmovsd  %xmm5, (%r14)
    vmulsd  (%rsi), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %rsi
    decq    %rcx
    jmp     inner_scalar

inner_done:
    # Horizontal sum of ymm2 -> xmm4[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

    # Horizontal sum of ymm3 -> xmm5[0]
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5

    # Store tmp[i]
    movsd   %xmm4, (%r15)

    # y[i] = alpha * tmp[i] + beta * dotB
    mulsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%rbx)

    # Advance to next row
    addq    %r11, %r13
    addq    %r11, %r14
    addq    $8, %r15
    addq    $8, %rbx

    jmp     outer_loop

done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
