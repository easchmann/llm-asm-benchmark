.section .text
.globl sort8
.type sort8, @function
sort8:
    # rdi = n (multiple of 8), rsi = a (array of long)
    # Save callee-saved registers used for loop counter and 8th element
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12            # r12 = n
    shrq    $3, %r12              # r12 = number of blocks (n/8)
    testq   %r12, %r12
    jz      .Lend

.Lloop:
    # Load 8 elements into registers
    # R0=rax, R1=rdx, R2=r8, R3=r9, R4=r10, R5=r11, R6=rdi, R7=r13
    movq    (%rsi), %rax
    movq    8(%rsi), %rdx
    movq    16(%rsi), %r8
    movq    24(%rsi), %r9
    movq    32(%rsi), %r10
    movq    40(%rsi), %r11
    movq    48(%rsi), %rdi
    movq    56(%rsi), %r13

    # --- 19-comparator optimal sorting network for 8 elements ---
    # Layer 1
    cmpq    %rdx, %rax; jle 1f; xchgq %rax, %rdx; 1:
    cmpq    %r9, %r8; jle 2f; xchgq %r8, %r9; 2:
    cmpq    %r11, %r10; jle 3f; xchgq %r10, %r11; 3:
    cmpq    %r13, %rdi; jle 4f; xchgq %rdi, %r13; 4:

    # Layer 2
    cmpq    %r8, %rax; jle 5f; xchgq %rax, %r8; 5:
    cmpq    %r9, %rdx; jle 6f; xchgq %rdx, %r9; 6:
    cmpq    %rdi, %r10; jle 7f; xchgq %r10, %rdi; 7:
    cmpq    %r13, %r11; jle 8f; xchgq %r11, %r13; 8:

    # Layer 3
    cmpq    %r8, %rdx; jle 9f; xchgq %rdx, %r8; 9:
    cmpq    %rdi, %r11; jle 10f; xchgq %r11, %rdi; 10:
    cmpq    %r10, %rax; jle 11f; xchgq %rax, %r10; 11:
    cmpq    %r13, %r9; jle 12f; xchgq %r9, %r13; 12:

    # Layer 4
    cmpq    %r11, %rdx; jle 13f; xchgq %rdx, %r11; 13:
    cmpq    %rdi, %r8; jle 14f; xchgq %r8, %rdi; 14:
    cmpq    %r9, %rax; jle 15f; xchgq %rax, %r9; 15:
    cmpq    %r13, %r10; jle 16f; xchgq %r10, %r13; 16:

    # Layer 5
    cmpq    %r10, %r8; jle 17f; xchgq %r8, %r10; 17:
    cmpq    %r11, %r9; jle 18f; xchgq %r9, %r11; 18:

    # Layer 6
    cmpq    %r10, %r9; jle 19f; xchgq %r9, %r10; 19:

    # Store sorted elements back
    movq    %rax, (%rsi)
    movq    %rdx, 8(%rsi)
    movq    %r8, 16(%rsi)
    movq    %r9, 24(%rsi)
    movq    %r10, 32(%rsi)
    movq    %r11, 40(%rsi)
    movq    %rdi, 48(%rsi)
    movq    %r13, 56(%rsi)

    # Next block
    addq    $64, %rsi
    decq    %r12
    jnz     .Lloop

.Lend:
    popq    %r13
    popq    %r12
    ret
.size sort8, .-sort8
