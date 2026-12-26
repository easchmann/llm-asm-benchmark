    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    pushq   %rbx
    xorl    %ebx, %ebx      # rbx = 0 (running sum)

    # rdi = n, rsi = a, rdx = out
    .loop:
    testq   %rdi, %rdi
    jz      .done

    decq    %rdi
    movq    (%rsi), %rax
    addq    %rax, %rbx
    movq    %rbx, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx

    jmp     .loop

    .done:
    popq    %rbx
    ret
    .size prefix_sum, .-prefix_sum
