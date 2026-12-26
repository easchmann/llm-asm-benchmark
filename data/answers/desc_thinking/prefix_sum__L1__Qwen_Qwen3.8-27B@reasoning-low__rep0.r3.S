.code64
.text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # %rdi = n, %rsi = a, %rdx = out
    xorq %r12, %r12              # carry = 0

.Lmain:
    cmpq $8, %rdi
    jb  .Ltail

    movq  (%rsi),      %r8
    movq  8(%rsi),     %r9
    movq  16(%rsi),    %r10
    movq  24(%rsi),    %r11
    movq  32(%rsi),    %r13
    movq  40(%rsi),    %r14
    movq  48(%rsi),    %r15
    movq  56(%rsi),    %rbx

    # Intra-block prefix sums
    addq  %r8,  %r9
    addq  %r9,  %r10
    addq  %r10, %r11
    addq  %r11, %r13
    addq  %r13, %r14
    addq  %r14, %r15
    addq  %r15, %rbx

    # Add carry from previous block
    addq  %r12, %r8
    addq  %r12, %r9
    addq  %r12, %r10
    addq  %r12, %r11
    addq  %r12, %r13
    addq  %r12, %r14
    addq  %r12, %r15
    addq  %r12, %rbx

    # Store results
    movq  %r8,   (%rdx)
    movq  %r9,   8(%rdx)
    movq  %r10,  16(%rdx)
    movq  %r11,  24(%rdx)
    movq  %r13,  32(%rdx)
    movq  %r14,  40(%rdx)
    movq  %r15,  48(%rdx)
    movq  %rbx,  56(%rdx)

    # Update carry
    movq  %rbx, %r12

    addq  $64, %rsi
    addq  $64, %rdx
    subq  $8, %rdi
    jmp   .Lmain

.Ltail:
    testq %rdi, %rdi
    je    .Ldone

.Ltail_loop:
    movq  (%rsi), %r8
    addq  %r8, %r12
    movq  %r12, (%rdx)
    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rdi
    jnz   .Ltail_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size prefix_sum, . - prefix_sum
