# scal.S - void scal(long n, double a, double *x)
    .text
    .globl scal
    .type scal, @function

scal:
    # Save callee-saved register
    pushq   %rbx

    # Broadcast 'a' into ymm1 for the vector loop
    vbroadcastsd %xmm0, %ymm1

    # rdx = x pointer (current position)
    movq    %rsi, %rdx

    # Compute q = n >> 2 (number of 4-element chunks)
    movq    %rdi, %rax
    shrq    $2, %rax        # rax = q

    # Compute remainder = n & 3
    movq    %rdi, %rbx
    andq    $3, %rbx        # rbx = remainder (0..3)

    # Main vector loop: process 4 doubles per iteration using AVX
    testq   %rax, %rax
    jz      .tail_start     # if q == 0, skip vector loop

.vector_loop:
    # Load 4 doubles from (rdx)
    vmovupd (%rdx), %ymm2
    # Multiply by broadcasted 'a'
    vmulpd  %ymm1, %ymm2, %ymm2
    # Store back
    vmovupd %ymm2, (%rdx)

    # Advance pointer by 32 bytes (4 doubles)
    addq    $32, %rdx

    # Decrement q and loop if not zero
    decq    %rax
    jnz     .vector_loop

.tail_start:
    # Handle remaining elements (0..3)
    testq   %rbx, %rbx
    jz      .done           # no tail elements

    # Use xmm1 as scalar a (lower 64 bits already has a)
    movq    %rbx, %rcx      # rcx = tail count

.tail_loop:
    # Load double from (rdx)
    movsd   (%rdx), %xmm2
    # Multiply by 'a' (from xmm1)
    mulsd   %xmm1, %xmm2
    # Store back
    movsd   %xmm2, (%rdx)

    # Advance pointer by 8 bytes (1 double)
    addq    $8, %rdx

    # Decrement tail count and loop
    decq    %rcx
    jnz     .tail_loop

.done:
    # Restore callee-saved register
    popq    %rbx
    ret

.size scal, .-scal
