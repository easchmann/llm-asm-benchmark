    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    movq    %rsi, %r8           # r8 = input pointer
    movq    %rdx, %r9           # r9 = output pointer
    xorq    %r10, %r10          # r10 = running sum s = 0

    movq    %rdi, %r11          # r11 = n
    shrq    $2, %r11            # r11 = n / 4
    testq   %r11, %r11
    jz      .tail

.align 16
.loop4:
    movq    (%r8), %rax
    addq    %rax, %r10
    movq    %r10, (%r9)
    movq    8(%r8), %rax
    addq    %rax, %r10
    movq    %r10, 8(%r9)
    movq    16(%r8), %rax
    addq    %rax, %r10
    movq    %r10, 16(%r9)
    movq    24(%r8), %rax
    addq    %rax, %r10
    movq    %r10, 24(%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %r11
    jnz     .loop4

.tail:
    movq    %rdi, %rcx          # rcx = n
    andq    $3, %rcx            # rcx = n % 4
    testq   %rcx, %rcx
    jz      .done

    movq    (%r8), %rax
    addq    %rax, %r10
    movq    %r10, (%r9)
    decq    %rcx
    testq   %rcx, %rcx
    jz      .done

    movq    8(%r8), %rax
    addq    %rax, %r10
    movq    %r10, 8(%r9)
    decq    %rcx
    testq   %rcx, %rcx
    jz      .done

    movq    16(%r8), %rax
    addq    %rax, %r10
    movq    %r10, 16(%r9)

.done:
    ret
