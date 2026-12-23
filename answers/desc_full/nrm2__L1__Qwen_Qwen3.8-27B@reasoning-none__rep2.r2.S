/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i] * x[i])
 *
 * System V AMD64 ABI:
 *   arg1 (rdi): n
 *   arg2 (rsi): x (pointer to array of doubles)
 *   return value: xmm0
 */

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Save callee-saved registers we will use
    push    rbp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 16        # Align stack to 32 bytes (we pushed 6*8=48, so 48+16=64, multiple of 32)

    mov     r12, rsi      # r12 = x (pointer to array)
    mov     r13, rdi      # r13 = n
    xorpd   xmm0, xmm0    # xmm0 = 0.0 (accumulator for sum)

    # Main loop: process 2 doubles at a time while n >= 2
    # We'll use SSE2 to load two doubles at once

.loop_start:
    cmp     r13, 2
    jb      .loop_end     # if n < 2, exit main loop

    # Load two doubles from current position
    # r12 points to current element
    movapd  xmm1, [r12]   # xmm1 = x[2i], x[2i+1]

    # Compute squares: xmm2 = x[2i]^2, x[2i+1]^2
    mulpd   xmm2, xmm1, xmm1

    # Add to accumulator
    addpd   xmm0, xmm2

    # Advance pointer by 16 bytes (2 doubles)
    add     r12, 16
    sub     r13, 2

    jmp     .loop_start

.loop_end:
    # Handle remaining element (if n was odd)
    test    r13, r13
    jz      .compute_sqrt  # no remaining element

    # Load the last element
    movsd   xmm1, [r12]
    # Square it
    mulsd   xmm1, xmm1
    # Add to accumulator
    addsd   xmm0, xmm1

.compute_sqrt:
    # Extract one double from xmm0 (lower lane) and compute square root
    # sqrt the sum
    sqrtsd  xmm0, xmm0

    # Restore stack
    add     rsp, 16
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
