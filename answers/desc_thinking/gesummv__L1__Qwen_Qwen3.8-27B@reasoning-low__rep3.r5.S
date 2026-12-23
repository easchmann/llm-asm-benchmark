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

    # Arguments (System V AMD64):
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta
    # %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y

    vmovsd  %xmm0, %xmm10      # save alpha
    vmovsd  %xmm1, %xmm11      # save beta
    movq    %rdi, %r12         # r12 = n
    movq    %rsi, %r13         # r13 = A base
    movq    %rdx, %r14         # r14 = B base
    movq    %rcx, %r15         # r15 = tmp base
    movq    %r8,  %rbx         # rbx = x base
    # %r9 = y (used directly)

    # Row stride in bytes
    movq    %r12, %r10
    salq    $3, %r10           # r10 = n * 8

    # Outer loop counter
    movq    %r12, %rax

outer_loop:
    testq   %rax, %rax
    je      done

    decq    %rax

    # Zero 256-bit accumulators (4 doubles each)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Inner loop setup
    movq    %r13, %rcx         # rcx -> A row
    movq    %r14, %r8          # r8  -> B row
    movq    %rbx, %rsi         # rsi -> x
    movq    %r12, %r11
    shrq    $2, %r11           # r11 = n / 4

inner_vec:
    testq   %r11, %r11
    je      inner_tail

    vmovupd %ymm4, (%rcx)
    vmovupd %ymm5, (%r8)
    vmulpd  (%rsi), %ymm4, %ymm4
    vmulpd  (%rsi), %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $32, %rcx
    addq    $32, %r8
    addq    $32, %rsi
    decq    %r11
    jmp     inner_vec

inner_tail:
    movq    %r12, %r11
    andq    $3, %r11           # r11 = n % 4

inner_scalar:
    testq   %r11, %r11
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
    decq    %r11
    jmp     inner_scalar

inner_done:
    # Horizontal sum of ymm2 (4 doubles) -> xmm4[0]
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm4
    movhlps %xmm4, %xmm5
    addpd   %xmm5, %xmm4

    # Horizontal sum of ymm3 (4 doubles) -> xmm6[0]
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm6
    movhlps %xmm6, %xmm7
    addpd   %xmm7, %xmm6

    # Store tmp[i] = A·x
    movsd   %xmm4, (%r15)

    # y[i] = alpha * (A·x) + beta * (B·x)
    mulsd   %xmm10, %xmm4
    mulsd   %xmm11, %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r9)

    # Advance pointers to next row
    addq    %r10, %r13
    addq    %r10, %r14
    addq    $8, %r15
    addq    $8, %r9

    jmp     outer_loop

done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
