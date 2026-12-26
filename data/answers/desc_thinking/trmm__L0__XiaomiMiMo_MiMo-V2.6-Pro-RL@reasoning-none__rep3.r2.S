```asm
    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rcx, %rbx         # rbx = A
    movq %r8, %r15          # r15 = B
    movq %rdi, %r12         # r12 = m
    movq %rsi, %r13         # r13 = n

    # Strides in bytes
    leaq (%rdi,%rdi,4), %rax
    addq %rdi, %rax
    imulq $8, %rax, %r14    # r14 = m * 48 (A stride), assumes m >= 1
    imulq $8, %rsi, %r14    # r14 = n * 8 (B stride)

    # Broadcast alpha to ymm15
    vpermilpd $0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm15, %ymm15

    xorq %r9, %r9           # i = 0

.L_loop_i:
    cmpq %r12, %r9
    jge .L_done

    # j_byte_offset = 0
    xorq %r11, %r11

.L_loop_j:
