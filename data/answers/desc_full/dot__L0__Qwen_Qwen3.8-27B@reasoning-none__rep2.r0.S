    .text
    .globl dot
    .type dot, @function
    .p2align 4

dot:
    # rdi = n, rsi = x, rdx = y
    # System V calling convention:
    # arg1: rdi, arg2: rsi, arg3: rdx
    # Return value in xmm0

    # We'll compute the dot product in a loop.
    # Use xmm registers to accumulate the result.
    # We can unroll by 4 for efficiency.

    # Move n into a register for comparison
    mov     rax, rdi          # rax = n
    mov     r12, rsi          # r12 = x pointer
    mov     r13, rdx          # r13 = y pointer

    # Check if n is 0 (though problem says n >= 1, but let's handle it)
    cmp     rax, 0
    je      .Lend

    # Initialize accumulator to 0.0
    xorpd   xmm0, xmm0        # xmm0 = 0.0

    # Main loop: process 4 elements at a time if possible
    # First, process (n % 4) elements to align to 4
    mov     rcx, rax
    and     rcx, 3            # rcx = n % 4

    # Process remainder
    .Lrem:
    test    rcx, rcx
    je      .Lmain
    movsd   xmm1, [r12]
    mulsd   xmm1, [r13]
    addsd   xmm0, xmm1
    add     r12, 8
    add     r13, 8
    dec     rcx
    jmp     .Lrem

.Lmain:
    # Main loop: process 4 elements at a time
    # We need at least 4 elements left
    mov     rcx, rax
    shr     rcx, 2            # rcx = n / 4

    test    rcx, rcx
    je      .Lend

    # Pre-load some values and pipeline
    # Use multiple accumulators to reduce dependency chains
    # Let's use 4 accumulators for 4-wide unrolling with independent accumulators
    # Actually, let's keep it simpler: process 4 at a time with one accumulator
    # But to reduce latency, use 4 independent accumulators

    # Let me reconsider: use 4 accumulators, each handling every 4th element
    # Actually, simpler approach: unroll by 4, use 4 temporary xmm registers

    # Let's just do a straightforward unrolled loop by 4
    # Each iteration processes 4 elements

    # We'll use xmm1, xmm2, xmm3, xmm4 as temporary multipliers
    # And accumulate into xmm0 (or use 4 accumulators)

    # Let's use 4 accumulators: xmm0 (done), let me use xmm1-xmm4 as accumulators
    # Reset them
    xorpd   xmm1, xmm1
    xorpd   xmm2, xmm2
    xorpd   xmm3, xmm3
    xorpd   xmm4, xmm4

.Lloop4:
    # Load 4 doubles from x and y
    movsd   xmm5, [r12]
    movsd   xmm6, [r12+8]
    movsd   xmm7, [r12+16]
    movsd   xmm8, [r12+24]

    mulsd   xmm5, [r13]
    mulsd   xmm6, [r13+8]
    mulsd   xmm7, [r13+16]
    mulsd   xmm8, [r13+24]

    addsd   xmm1, xmm5
    addsd   xmm2, xmm6
    addsd   xmm3, xmm7
    addsd   xmm4, xmm8

    add     r12, 32
    add     r13, 32
    dec     rcx
    jnz     .Lloop4

    # Combine the 4 accumulators
    addsd   xmm1, xmm2
    addsd   xmm3, xmm4
    addsd   xmm1, xmm3
    addsd   xmm0, xmm1

.Lend:
    ret

    .size dot, .-dot
