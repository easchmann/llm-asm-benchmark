    .text
    .globl scal
    .type scal, @function

scal:
    # System V calling convention:
    # rdi = n
    # xmm0 = a (double)
    # rdx = x (pointer to double array)

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up local space for storing 'a' (needed for broadcastsd)
    subq    $32, %rsp

    # Save a to stack
    movsd   %xmm0, 0(%rsp)

    # Load parameters
    movq    %rdx, %r12    # r12 = x pointer
    movq    %rdi, %r13    # r13 = n

    # Broadcast a into ymm0
    vbroadcastsd 0(%rsp), %ymm0   # ymm0 = [a, a, a, a]

    # Main loop: process 4 doubles at a time
    # Condition: r13 >= 4
.L_main_loop:
    cmpq    $4, %r13
    jl      .L_done_main

    # Load 4 doubles (32 bytes) from x[r12]
    vmovupd (%r12), %ymm1
    # Multiply by a (ymm0 has broadcast a)
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%r12)

    # Update pointers and counter
    addq    $32, %r12     # 4 doubles * 8 bytes = 32 bytes
    subq    $4, %r13      # 4 elements processed

    jmp     .L_main_loop

.L_done_main:
    # r13 = remaining elements (0 to 3)
    # r12 = pointer to next unprocessed element

    # Handle remaining 0-3 elements
.L_rem_loop:
    testq   %r13, %r13
    je      .L_finish

    # Multiply current element by a
    movsd   (%r12), %xmm1
    mulsd   0(%rsp), %xmm1
    movsd   %xmm1, (%r12)

    addq    $8, %r12      # Next double
    subq    $1, %r13

    jmp     .L_rem_loop

.L_finish:
    # Restore stack
    addq    $32, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size scal, .-scal
