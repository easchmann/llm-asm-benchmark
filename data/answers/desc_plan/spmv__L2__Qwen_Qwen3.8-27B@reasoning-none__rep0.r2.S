    .section .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments (System V ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # [rsp+0] = y (7th arg)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save y pointer from stack
    # At function entry, RSP pointed to y.
    # After push rbp, mov rbp, rsp: RBP = RSP_entry - 8.
    # y is at RBP + 8.
    movq    8(%rbp), %rdx      # rdx = y

    # Save other arguments to callee-saved registers
    movq    %rdi, %rbx         # rbx = nrows
    movq    %rdx, %r12         # r12 = rowptr
    movq    %rcx, %r13         # r13 = col
    movq    %r8,  %r14         # r14 = val
    movq    %r9,  %r15         # r15 = x

    xorq    %rcx, %rcx         # i = 0

.L_outer_loop:
    cmpq    %rbx, %rcx
    jae     .L_outer_end

    # Load rowptr[i] and rowptr[i+1]
    # r12 = rowptr base
    leaq    (%r12, %rcx, 8), %rax
    movq    (%rax), %r8        # r8 = start_idx
    addq    $8, %rax
    movq    (%rax), %r9        # r9 = end_idx

    # count = end_idx - start_idx
    subq    %r8, %r9           # r9 = count

    # If count == 0, y[i] = 0.0
    testq   %r9, %r9
    je      .L_store_zero

    # Set up pointers to col and val
    leaq    (%r13, %r8, 8), %rax   # rax = col + start_idx
    leaq    (%r14, %r8, 8), %r10   # r10 = val + start_idx

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    # Main loop: process 32 elements at a time
.L_inner_main:
    cmpq    $32, %r9
    jb      .L_inner_tail

    # Block 1
    vmovdqa %ymm4, (%rax)
    vgatherqpd %ymm5, 8(%r15, %ymm4)
    vmovupd %ymm6, (%r10)
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    # Advance pointers
    addq    $64, %rax
    addq    $64, %r10

    # Block 2
    vmovdqa %ymm4, (%rax)
    vgatherqpd %ymm5, 8(%r15, %ymm4)
    vmovupd %ymm6, (%r10)
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    addq    $64, %rax
    addq    $64, %r10

    # Block 3
    vmovdqa %ymm4, (%rax)
    vgatherqpd %ymm5, 8(%r15, %ymm4)
    vmovupd %ymm6, (%r10)
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    addq    $64, %rax
    addq    $64, %r10

    # Block 4
    vmovdqa %ymm4, (%rax)
    vgatherqpd %ymm5, 8(%r15, %ymm4)
    vmovupd %ymm6, (%r10)
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    subq    $32, %r9
    jmp     .L_inner_main

.L_inner_tail:
    # Initialize scalar tail accumulator
    vxorpd  %xmm6, %xmm6, %xmm6

.L_inner_tail_scalar:
    testq   %r9, %r9
    je      .L_inner_done

    movq    (%rax), %r11         # r11 = col[k]
    movsd   %xmm4, (%r10)        # xmm4 = val[k]
    leaq    8(%r15, %r11), %r11  # r11 = &x[col[k]]
    movsd   %xmm5, (%r11)        # xmm5 = x[col[k]]
    vmulpd  %xmm4, %xmm5, %xmm5  # xmm5 = val * x
    vaddpd  %xmm5, %xmm6, %xmm6  # acc_tail += ...

    # Advance pointers
    addq    $8, %rax
    addq    $8, %r10
    decq    %r9
    jmp     .L_inner_tail_scalar

.L_inner_done:
    # Sum ymm1, ymm2, ymm3 into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0
    # ymm0 = [d0, d1, d2, d3]
    # We want d0+d1+d2+d3
    # vextractf128 $1, %ymm0, %xmm1 -> xmm1 = [d2, d3]
    # vaddpd %xmm0, %xmm1, %xmm1 -> xmm1 = [d0+d2, d1+d3]
    # movhlps %xmm1, %xmm2 -> xmm2 = [d1+d3, ...]
    # vaddpd %xmm1, %xmm2, %xmm2 -> xmm2 = [d0+d1+d2+d3, ...]
    # movlpd %xmm2, %xmm0 -> xmm0 = [d0+d1+d2+d3]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    movhlps %xmm1, %xmm2
    vaddpd  %xmm1, %xmm2, %xmm2
    movlpd  %xmm2, %xmm0

    # Add tail sum (xmm6) to result (xmm0)
    vaddpd  %xmm6, %xmm0, %xmm0

    # Store y[i]
    leaq    (%rdx, %rcx, 8), %r11
    movsd   %xmm0, (%r11)

    jmp     .L_outer_next

.L_store_zero:
    # y[i] = 0.0
    leaq    (%rdx, %rcx, 8), %r11
    movq    $0, (%r11)

.L_outer_next:
    incq    %rcx
    jmp     .L_outer_loop

.L_outer_end:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
