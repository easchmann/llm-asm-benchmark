# x86-64 GNU assembler, AT&T syntax, System V ABI
# sort8(long n, long *a)
# Sorts each group of 8 consecutive longs in ascending order (in-place).
# n is a positive multiple of 8.

.text
.globl sort8
.type sort8, @function
sort8:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = a
    # Convert n to number of groups (n >> 3)
    movq    %rdi, %rax        # rax = n
    shrq    $3, %rax          # rax = number of groups

    testq   %rax, %rax
    jz      .Ldone

.Lgroup_loop:
    # Process one group of 8 elements starting at rsi
    # Elements are at rsi+0, rsi+8, ..., rsi+56

    # Load all 8 elements into registers
    # R0=rdi, R1=r8, R2=r9, R3=r10, R4=r11, R5=r12, R6=r13, R7=r14
    movq    (%rsi), %rdi
    movq    8(%rsi), %r8
    movq    16(%rsi), %r9
    movq    24(%rsi), %r10
    movq    32(%rsi), %r11
    movq    40(%rsi), %r12
    movq    48(%rsi), %r13
    movq    56(%rsi), %r14

    # Sorting network for 8 elements (19 comparators)
    # Stage 1: (0,1), (2,3), (4,5), (6,7)
    cmpq    %rdi, %r8
    jg      .L_cs_1_swap
    jmp     .L_cs_1_end
    .L_cs_1_swap:
    movq    %rdi, %r15
    movq    %r8, %rdi
    movq    %r15, %r8
    .L_cs_1_end:

    cmpq    %r9, %r10
    jg      .L_cs_2_swap
    jmp     .L_cs_2_end
    .L_cs_2_swap:
    movq    %r9, %r15
    movq    %r10, %r9
    movq    %r15, %r10
    .L_cs_2_end:

    cmpq    %r11, %r12
    jg      .L_cs_3_swap
    jmp     .L_cs_3_end
    .L_cs_3_swap:
    movq    %r11, %r15
    movq    %r12, %r11
    movq    %r15, %r12
    .L_cs_3_end:

    cmpq    %r13, %r14
    jg      .L_cs_4_swap
    jmp     .L_cs_4_end
    .L_cs_4_swap:
    movq    %r13, %r15
    movq    %r14, %r13
    movq    %r15, %r14
    .L_cs_4_end:

    # Stage 2: (0,2), (1,3), (4,6), (5,7)
    cmpq    %rdi, %r9
    jg      .L_cs_5_swap
    jmp     .L_cs_5_end
    .L_cs_5_swap:
    movq    %rdi, %r15
    movq    %r9, %rdi
    movq    %r15, %r9
    .L_cs_5_end:

    cmpq    %r8, %r10
    jg      .L_cs_6_swap
    jmp     .L_cs_6_end
    .L_cs_6_swap:
    movq    %r8, %r15
    movq    %r10, %r8
    movq    %r15, %r10
    .L_cs_6_end:

    cmpq    %r11, %r13
    jg      .L_cs_7_swap
    jmp     .L_cs_7_end
    .L_cs_7_swap:
    movq    %r11, %r15
    movq    %r13, %r11
    movq    %r15, %r13
    .L_cs_7_end:

    cmpq    %r12, %r14
    jg      .L_cs_8_swap
    jmp     .L_cs_8_end
    .L_cs_8_swap:
    movq    %r12, %r15
    movq    %r14, %r12
    movq    %r15, %r14
    .L_cs_8_end:

    # Stage 3: (0,4), (1,5), (2,6), (3,7)
    cmpq    %rdi, %r11
    jg      .L_cs_9_swap
    jmp     .L_cs_9_end
    .L_cs_9_swap:
    movq    %rdi, %r15
    movq    %r11, %rdi
    movq    %r15, %r11
    .L_cs_9_end:

    cmpq    %r8, %r12
    jg      .L_cs_10_swap
    jmp     .L_cs_10_end
    .L_cs_10_swap:
    movq    %r8, %r15
    movq    %r12, %r8
    movq    %r15, %r12
    .L_cs_10_end:

    cmpq    %r9, %r13
    jg      .L_cs_11_swap
    jmp     .L_cs_11_end
    .L_cs_11_swap:
    movq    %r9, %r15
    movq    %r13, %r9
    movq    %r15, %r13
    .L_cs_11_end:

    cmpq    %r10, %r14
    jg      .L_cs_12_swap
    jmp     .L_cs_12_end
    .L_cs_12_swap:
    movq    %r10, %r15
    movq    %r14, %r10
    movq    %r15, %r14
    .L_cs_12_end:

    # Stage 4: (1,2), (4,5), (6,7)
    cmpq    %r8, %r9
    jg      .L_cs_13_swap
    jmp     .L_cs_13_end
    .L_cs_13_swap:
    movq    %r8, %r15
    movq    %r9, %r8
    movq    %r15, %r9
    .L_cs_13_end:

    cmpq    %r11, %r12
    jg      .L_cs_14_swap
    jmp     .L_cs_14_end
    .L_cs_14_swap:
    movq    %r11, %r15
    movq    %r12, %r11
    movq    %r15, %r12
    .L_cs_14_end:

    cmpq    %r13, %r14
    jg      .L_cs_15_swap
    jmp     .L_cs_15_end
    .L_cs_15_swap:
    movq    %r13, %r15
    movq    %r14, %r13
    movq    %r15, %r14
    .L_cs_15_end:

    # Stage 5: (2,3), (5,6)
    cmpq    %r9, %r10
    jg      .L_cs_16_swap
    jmp     .L_cs_16_end
    .L_cs_16_swap:
    movq    %r9, %r15
    movq    %r10, %r9
    movq    %r15, %r10
    .L_cs_16_end:

    cmpq    %r12, %r13
    jg      .L_cs_17_swap
    jmp     .L_cs_17_end
    .L_cs_17_swap:
    movq    %r12, %r15
    movq    %r13, %r12
    movq    %r15, %r13
    .L_cs_17_end:

    # Stage 6: (1,3), (4,6)
    cmpq    %r8, %r10
    jg      .L_cs_18_swap
    jmp     .L_cs_18_end
    .L_cs_18_swap:
    movq    %r8, %r15
    movq    %r10, %r8
    movq    %r15, %r10
    .L_cs_18_end:

    cmpq    %r11, %r13
    jg      .L_cs_19_swap
    jmp     .L_cs_19_end
    .L_cs_19_swap:
    movq    %r11, %r15
    movq    %r13, %r11
    movq    %r15, %r13
    .L_cs_19_end:

    # Store back to memory
    movq    %rdi, (%rsi)
    movq    %r8, 8(%rsi)
    movq    %r9, 16(%rsi)
    movq    %r10, 24(%rsi)
    movq    %r11, 32(%rsi)
    movq    %r12, 40(%rsi)
    movq    %r13, 48(%rsi)
    movq    %r14, 56(%rsi)

    # Advance to next group
    addq    $64, %rsi
    decq    %rax
    jnz     .Lgroup_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

.size sort8, .-sort8
