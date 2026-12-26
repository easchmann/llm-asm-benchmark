    .text
    .globl scal
    .type scal, @function
scal:
    # System V calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rdx = x (double *)

    # Save callee-saved register rbx
    pushq   %rbx

    # Save n to rbx (loop counter)
    movq    %rdi, %rbx

    # x is already in rdx, we'll use it as our pointer
    # (we'll use rdx as the running pointer, it's caller-saved so no save needed)

    # Broadcast scalar a (xmm0) to ymm1: [a, a, a, a, a, a, a, a]
    vbroadcastsd %xmm0, %ymm1

    # Main vector loop: process 8 doubles at a time
    # while rbx >= 8
.Lmain_loop:
    cmpq    $8, %rbx
    jl      .Ltail_loop

    # Load 8 doubles (unaligned)
    vmovupd %ymm0, (%rdx)      # temporary: we'll load into ymm2
    # Actually let's use ymm2 for the data
    vmovupd (%rdx), %ymm2
    # Multiply by vector a
    vmulpd  %ymm2, %ymm1, %ymm2
    # Store back
    vmovupd %ymm2, (%rdx)

    # Advance pointer by 8 * 8 = 64 bytes
    addq    $64, %rdx
    # Decrease counter
    subq    $8, %rbx

    # Loop back if still >= 8
    cmpq    $8, %rbx
    jge     .Lmain_loop

.Ltail_loop:
    # Handle remaining 0-7 elements with scalar operations
    # while rbx > 0
    testq   %rbx, %rbx
    je      .Ldone

    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)

    addq    $8, %rdx
    decq    %rbx
    testq   %rbx, %rbx
    jnz     .Ltail_loop

.Ldone:
    popq    %rbx
    ret

    .size scal, .-scal
