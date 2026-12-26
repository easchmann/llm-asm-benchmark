.text
.globl prefix_sum
prefix_sum:
    movq $0, %rax
    movq %rdi, %rcx

.loop:
    cmpq $4, %rcx
    jl  .tail
    addq  (%rsi), %rax
    movq  %rax, (%rdx)
    addq  8(%rsi), %rax
    movq  %rax, 8(%rdx)
    addq  16(%rsi), %rax
    movq  %rax, 16(%rdx)
    addq  24(%rsi), %rax
    movq  %rax, 24(%rdx)
    addq  $32, %rsi
    addq  $32, %rdx
    subq  $4, %rcx
    jmp   .loop

.tail:
    testq %rcx, %rcx
    jz    .done
    addq  (%rsi), %rax
    movq  %rax, (%rdx)
    decq  %rcx
    jz    .done
    addq  8(%rsi), %rax
    movq  %rax, 8(%rdx)
    decq  %rcx
    jz    .done
    addq  16(%rsi), %rax
    movq  %rax, 16(%rdx)

.done:
    ret
