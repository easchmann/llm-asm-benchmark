.text
.globl axpy
.type axpy, @function

axpy:
    # System V calling convention (Linux x86-64):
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

    # Broadcast a to all 4 lanes of ymm1
    # a is in xmm0, so we can broadcast it to ymm1
    vbroadcastsd (%rsp), %ymm1  # This won't work directly since a is in xmm0

    # Let's use a different approach: broadcast from xmm0 to ymm1
    # We can use vmovd + vbroadcastf128, or simpler:
    # Move xmm0 to ymm0 (only lower 128 bits matter for the broadcast source)
    # Then use vbroadcastf128 to get all 4 lanes
    movd    %xmm0, %xmm1        # xmm1 = a (in lower 64 bits, upper bits don't matter for vbroadcastsd)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [a, a, a, a]

    # Compute main loop iteration count: n / 4
    # Handle remainder: n % 4
    movq    %r14, %r15
    shrq    $2, %r15            # r15 = n / 4 (number of vector iterations)
    andq    $3, %r14            # r14 = n % 4 (remainder)

    # Main vector loop: process 4 doubles at a time
.Lmain_loop:
    testq   %r15, %r15
    je      .Lmain_loop_done
    vmovupd (%r12), %ymm2       # load 4 doubles from x
    vmovupd (%r13), %ymm3       # load 4 doubles from y
    vmulpd  %ymm2, %ymm2, %ymm1 # ymm2 = a * x
    vaddpd  %ymm3, %ymm3, %ymm2 # ymm3 = y + a*x
    vmovupd %ymm3, (%r13)       # store result to y
    addq    $32, %r12           # x += 32
    addq    $32, %r13           # y += 32
    decq    %r15
    jmp     .Lmain_loop

.Lmain_loop_done:
    # Handle remainder (r14 elements, 0 to 3)
.Lremainder_loop:
    testq   %r14, %r14
    je      .Lremainder_done
    movsd   (%r12), %xmm2       # xmm2 = x[i]
    mulsd   %xmm1, %xmm2        # xmm2 = a * x[i] (using lower part of ymm1 which is a)
    addsd   (%r13), %xmm2       # xmm2 += y[i]
    movsd   %xmm2, (%r13)       # store y[i] = result
    addq    $8, %r12            # x += 8
    addq    $8, %r13            # y += 8
    decq    %r14
    jmp     .Lremainder_loop

.Lremainder_done:
    # Restore stack pointer and callee-saved registers
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size axpy, .-axpy
