.section .rodata
.align 16
.Ltable:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5
    .byte 1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5
    .byte 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6
    .byte 1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5
    .byte 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6
    .byte 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6
    .byte 3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7
    .byte 1, 2, 2, 3, 2, 3, 3, 4, 2, 3, 3, 4, 3, 4, 4, 5
    .byte 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6
    .byte 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6
    .byte 3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7
    .byte 2, 3, 3, 4, 3, 4, 4, 5, 3, 4, 4, 5, 4, 5, 5, 6
    .byte 3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7
    .byte 3, 4, 4, 5, 4, 5, 5, 6, 4, 5, 5, 6, 5, 6, 6, 7
    .byte 4, 5, 5, 6, 5, 6, 6, 7, 5, 6, 6, 7, 6, 7, 7, 8

.section .text
.global popcount
.type popcount, @function
popcount:
    # Arguments: rdi = n, rsi = a, rdx = counts
    testq %rdi, %rdi
    jle .Lend

    # Check if POPCNT instruction is available (CPUID leaf 1, ECX bit 23)
    pushq %rbx
    movl $1, %eax
    cpuid
    testl $0x800000, %ecx
    popq %rbx
    jnz .Lpopcnt_loop

    # Fallback: software popcount using lookup table
.Lsw_loop:
    movq (%rsi), %rax
    addq $8, %rsi

    movzbl %al, %ecx
    movq %rax, %r8
    shrq $8, %r8
    movzbl %r8b, %r8d

    movq %rax, %r9
    shrq $16, %r9
    movzbl %r9b, %r9d
    movq %rax, %r10
    shrq $24, %r10
    movzbl %r10b, %r10d

    movq %rax, %r11
    shrq $32, %r11
    movzbl %r11b, %r11d
    movq %rax, %r12
    shrq $40, %r12
    movzbl %r12b, %r12d

    movq %rax, %r13
    shrq $48, %r13
    movzbl %r13b, %r13d
    movq %rax, %r14
    shrq $56, %r14
    movzbl %r14b, %r14d

    leaq .Ltable(%rip), %r15
    movzbl (%r15, %rcx, 1), %ecx
    movzbl (%r15, %r8, 1), %r8d
    addl %r8d, %ecx
    movzbl (%r15, %r9, 1), %r9d
    addl %r9d, %ecx
    movzbl (%r15, %r10, 1), %r10d
    addl %r10d, %ecx
    movzbl (%r15, %r11, 1), %r11d
    addl %r11d, %ecx
    movzbl (%r15, %r12, 1), %r12d
    addl %r12d, %ecx
    movzbl (%r15, %r13, 1), %r13d
    addl %r13d, %ecx
    movzbl (%r15, %r14, 1), %r14d
    addl %r14d, %ecx

    movq %rcx, (%rdx)
    addq $8, %rdx
    decq %rdi
    jnz .Lsw_loop
    ret

.Lpopcnt_loop:
    # Vectorized POPCNT with 4x unrolling
    movq %rdi, %rcx
    andq $3, %rcx
    shrq $2, %rdi
    jz .Lpopcnt_tail

.Lpopcnt_vector:
    popcnt (%rsi), %r8
    popcnt 8(%rsi), %r9
    popcnt 16(%rsi), %r10
    popcnt 24(%rsi), %r11
    movq %r8, (%rdx)
    movq %r9, 8(%rdx)
    movq %r10, 16(%rdx)
    movq %r11, 24(%rdx)
    addq $32, %rsi
    addq $32, %rdx
    decq %rdi
    jnz .Lpopcnt_vector

    testq %rcx, %rcx
    jz .Lend

.Lpopcnt_tail:
    popcnt (%rsi), %r8
    movq %r8, (%rdx)
    decq %rcx
    jz .Lend
    addq $8, %rsi
    addq $8, %rdx
    popcnt (%rsi), %r8
    movq %r8, (%rdx)
    decq %rcx
    jz .Lend
    addq $8, %rsi
    addq $8, %rdx
    popcnt (%rsi), %r8
    movq %r8, (%rdx)

.Lend:
    ret
.size popcount, .-popcount
