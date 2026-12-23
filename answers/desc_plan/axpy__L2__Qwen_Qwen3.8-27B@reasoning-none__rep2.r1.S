    .text
    .globl axpy
    .type axpy, @function
axpy:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double *)
    # rdx = y (double *)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Save arguments to stable registers
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r12          # r12 = x pointer
    movq    %rdx, %r13          # r13 = y pointer
    # xmm0 = a (scalar double)

    # Broadcast a to all lanes of ymm12
    # a is in xmm0. vmovq ymm12, xmm0 puts a in the lower 64 bits of ymm12.
    # vmovddup ymm12, ymm12 duplicates the lower 64-bit double to all four 64-bit lanes.
    vmovq   ymm12, xmm0         # ymm12 = [a, 0, 0, 0]
    vmovddup ymm12, ymm12       # ymm12 = [a, a, a, a]

    # Compute main loop iteration count: n / 4
    # Handle remainder: n % 4
    movq    %r14, %r15
    shrq    $2, %r15            # r15 = n / 4
    andq    $3, %r14            # r14 = n % 4 (remainder)

    # Main vector loop: process 4 doubles at a time
.Lmain_loop:
    cmpq    $0, %r15
    je      .Lmain_loop_done
    vmovupd ymm13, (%r12)       # load 4 doubles from x
    vmovupd ymm14, (%r13)       # load 4 doubles from y
    vmulpd  ymm13, ymm13, ymm12 # ymm13 = a * x
    vaddpd  ymm14, ymm14, ymm13 # ymm14 = y + a*x
    vmovupd (%r13), ymm14       # store result to y
    addq    $32, %r12           # x += 32
    addq    $32, %r13           # y += 32
    decq    %r15
    jmp     .Lmain_loop

.Lmain_loop_done:
    # Handle remainder (r14 elements, 0 to 3)
.Lremainder_loop:
    cmpq    $0, %r14
    je      .Lremainder_done
    movsd   xmm13, (%r12)       # xmm13 = x[i]
    mulsd   xmm13, xmm0         # xmm13 = a * x[i]
    addsd   xmm13, (%r13)       # xmm13 += y[i]
    movsd   (%r13), xmm13       # store y[i] = result
    addq    $8, %r12            # x += 8
    addq    $8, %r13            # y += 8
    decq    %r14
    jmp     .Lremainder_loop

.Lremainder_done:
    # Restore callee-saved registers
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size axpy, .-axpy
