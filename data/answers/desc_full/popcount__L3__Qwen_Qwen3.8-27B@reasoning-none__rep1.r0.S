    .text
    .globl popcount
    .type popcount, @function

popcount:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %r13        # n
    movq    %rsi, %r14        # a
    movq    %rdx, %r15        # counts

    testq   %r13, %r13
    jle     .Lend

    # Preload 8 elements using SSE2
    # We need to handle the case where n < 8 carefully
    # Use a loop that processes 8 at a time when possible

    # Load 8 unsigned longs into mm registers (xmm0-xmm7)
    # Each xmm register holds 2 x 32-bit, but we want 64-bit elements
    # Actually, we can use 4 xmm registers to hold 8 x 64-bit values
    # Let me reconsider: use 4 SSE2 registers, each holding 2 x 64-bit? No, SSE2 xmm is 128 bits = 2 x 64-bit.
    # So 4 xmm registers can hold 8 x 64-bit values.
    # But we can only do popcnt on 32-bit in SSE2? No, POPCNT is scalar only.
    # Hmm, POPCNT is a scalar instruction operating on a 32 or 64-bit integer register.
    # So we need to extract each 64-bit element and use POPCNT.
    # Let's use a different approach: process 8 elements at a time, extracting each 64-bit value.

    # Actually, let's think more carefully. We can use SSE2 to load 8 bytes at a time,
    # but POPCNT is scalar. So the best approach is to loop over elements and use POPCNT.
    # But we can still vectorize the loads. Let me just do a simple loop with POPCNT.

    # Simple approach: loop n times, load each 64-bit element, popcnt, store result.
    # This is straightforward and correct.

    movq    $0, %rbx          # i = 0

.Lloop:
    cmpq    %rbx, %r13
    jge     .Lend

    # Load a[i]
    movq    (%r14, %rbx, 8), %rax
    # Count bits
    popcntq %rax, %rax
    # Store counts[i]
    movq    %rax, (%r15, %rbx, 8)

    incq    %rbx
    jmp     .Lloop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
