    .text
    .globl dot
    .type dot, @function

dot:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # x
    movq    %rdx, %r14    # y

    # Initialize accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0

    # Main vectorized loop: process 4 doubles at a time
.Lmain_loop:
    cmpq    $4, %r12
    jb      .Ltail

    # Load 4 doubles from x and y
    vmovupd (%r13), %ymm1
    vmovupd (%r14), %ymm2

    # Multiply and add to accumulator
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers and decrement counter
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %r12
    jmp     .Lmain_loop

.Ltail:
    # Unpack the 4 lanes of ymm0 into scalar accumulators
    # ymm0 layout:
    # ymm0[0:63]   = lane 0
    # ymm0[64:127] = lane 1
    # ymm0[128:191] = lane 2
    # ymm0[192:255] = lane 3
    #
    # xmm0 = ymm0[0:127]  (lanes 0 and 1)
    # xmm8 = ymm0[128:255] (lanes 2 and 3)

    # Lane 0: low 64 bits of xmm0
    movsd   %xmm0, %xmm4

    # Lane 1: high 64 bits of xmm0
    movhpd  %xmm0, %xmm5

    # Extract upper 128 bits of ymm0 into xmm8
    vextractf128 $1, %ymm0, %xmm8

    # Lane 2: low 64 bits of xmm8
    movsd   %xmm8, %xmm6

    # Lane 3: high 64 bits of xmm8
    movhpd  %xmm8, %xmm7

    # Tail loop: process remaining 0-3 elements
    movq    %r12, %r15    # r15 = number of remaining elements (0-3)

    # Handle tail cases explicitly
    cmpq    $3, %r15
    je      .Ltail_3

    cmpq    $2, %r15
    je      .Ltail_2

    cmpq    $1, %r15
    je      .Ltail_1

    # r15 == 0, skip to done
    jmp     .Ltail_done

.Ltail_3:
    # Process 3 tail elements
    # Element 0 -> Lane 0
    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm4

    # Element 1 -> Lane 1
    movsd   8(%r13), %xmm3
    movsd   8(%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm5

    # Element 2 -> Lane 2
    movsd   16(%r13), %xmm3
    movsd   16(%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm6

    jmp     .Ltail_done

.Ltail_2:
    # Process 2 tail elements
    # Element 0 -> Lane 0
    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm4

    # Element 1 -> Lane 1
    movsd   8(%r13), %xmm3
    movsd   8(%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm5

    jmp     .Ltail_done

.Ltail_1:
    # Process 1 tail element
    # Element 0 -> Lane 0
    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm4

.Ltail_done:
    # Final summation: combine the 4 partial sums
    addsd   %xmm5, %xmm4    # xmm4 = lane0 + lane1
    addsd   %xmm7, %xmm6    # xmm6 = lane2 + lane3
    addsd   %xmm6, %xmm4    # xmm4 = (lane0+lane1) + (lane2+lane3)

    # Move result to xmm0 for return
    movsd   %xmm4, %xmm0

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret

    .size dot, .-dot
