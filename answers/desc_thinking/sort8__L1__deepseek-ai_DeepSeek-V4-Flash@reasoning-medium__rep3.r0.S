    .text
    .globl sort8
    .type sort8, @function
sort8:
    // save callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // rcx = n/8 (number of groups)
    movq %rdi, %rcx
    shrq $3, %rcx

    // rsi = a, will advance by 64 bytes per iteration
.Lsort8_loop:
    testq %rcx, %rcx
    jz .Lsort8_done

    // load 8 elements
    movq 0(%rsi), %r8
    movq 8(%rsi), %r9
    movq 16(%rsi), %r10
    movq 24(%rsi), %r11
    movq 32(%rsi), %r12
    movq 40(%rsi), %r13
    movq 48(%rsi), %r14
    movq 56(%rsi), %r15

    // Sorting network (19 compare-exchanges)
    // Layer 1
    movq %r8, %rax
    cmpq %r8, %r9
    cmovgq %r9, %r8
    cmovgq %rax, %r9

    movq %r10, %rax
    cmpq %r10, %r11
    cmovgq %r11, %r10
    cmovgq %rax, %r11

    movq %r12, %rax
    cmpq %r12, %r13
    cmovgq %r13, %r12
    cmovgq %rax, %r13

    movq %r14, %rax
    cmpq %r14, %r15
    cmovgq %r15, %r14
    cmovgq %rax, %r15

    // Layer 2
    movq %r8, %rax
    cmpq %r8, %r10
    cmovgq %r10, %r8
    cmovgq %rax, %r10

    movq %r9, %rax
    cmpq %r9, %r11
    cmovgq %r11, %r9
    cmovgq %rax, %r11

    movq %r12, %rax
    cmpq %r12, %r14
    cmovgq %r14, %r12
    cmovgq %rax, %r14

    movq %r13, %rax
    cmpq %r13, %r15
    cmovgq %r15, %r13
    cmovgq %rax, %r15

    // Layer 3
    movq %r9, %rax
    cmpq %r9, %r10
    cmovgq %r10, %r9
    cmovgq %rax, %r10

    movq %r13, %rax
    cmpq %r13, %r14
    cmovgq %r14, %r13
    cmovgq %rax, %r14

    movq %r8, %rax
    cmpq %r8, %r12
    cmovgq %r12, %r8
    cmovgq %rax, %r12

    movq %r11, %rax
    cmpq %r11, %r15
    cmovgq %r15, %r11
    cmovgq %rax, %r15

    // Layer 4
    movq %r9, %rax
    cmpq %r9, %r13
    cmovgq %r13, %r9
    cmovgq %rax, %r13

    movq %r10, %rax
    cmpq %r10, %r14
    cmovgq %r14, %r10
    cmovgq %rax, %r14

    movq %r9, %rax
    cmpq %r9, %r12
    cmovgq %r12, %r9
    cmovgq %rax, %r12

    movq %r11, %rax
    cmpq %r11, %r14
    cmovgq %r14, %r11
    cmovgq %rax, %r14

    // Layer 5
    movq %r10, %rax
    cmpq %r10, %r12
    cmovgq %r12, %r10
    cmovgq %rax, %r12

    movq %r11, %rax
    cmpq %r11, %r13
    cmovgq %r13, %r11
    cmovgq %rax, %r13

    movq %r11, %rax
    cmpq %r11, %r12
    cmovgq %r12, %r11
    cmovgq %rax, %r12

    // store back
    movq %r8, 0(%rsi)
    movq %r9, 8(%rsi)
    movq %r10, 16(%rsi)
    movq %r11, 24(%rsi)
    movq %r12, 32(%rsi)
    movq %r13, 40(%rsi)
    movq %r14, 48(%rsi)
    movq %r15, 56(%rsi)

    // advance pointer and decrement counter
    addq $64, %rsi
    decq %rcx
    jmp .Lsort8_loop

.Lsort8_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    .size sort8, .-sort8
