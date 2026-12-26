    .text
    .globl popcount
    .type popcount, @function
popcount:
    // Arguments:
    //   rdi = n
    //   rsi = a
    //   rdx = counts
    //
    // We'll use AVX2 throughout for 32-byte vectors.

    // Save callee-saved registers we use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // We'll process 4 elements at a time with 128-bit vectors to use SSE4.2 popcnt instant.
    // Actually, we can use AVX2: 4*64-bit popcount per 256-bit vector with __builtin_popcountll.
    // But no intrinsic. We'll implement a bit-sliced popcount using SIMD.
    //
    // Better approach: use SSE2/AVX2 to compute popcount for 16 bytes at a time.
    // We can use a nibble lookup table.
    //
    // We'll process 4 elements per iteration using 128-bit SSE2.
    // Each 128-bit vector holds 2 unsigned longs.  We'll vectorize the popcount.
    //
    // But for simplicity and correctness, let's use scalar popcnt on 64-bit values.
    // However, the requirement says "you may use SSE2, AVX and AVX2" but not required.
    // Using scalar popcnt is fine as long as we don't call functions.
    //
    // Since we have to handle arbitrary n, we can use a loop.
    // For each i, we compute popcount of a[i] using hardware popcnt instruction (SSE4.2/ABM).
    // That's the simplest and fastest.  The instruction is .byte 0xf3 0x48 0x0f 0xb8 /r (popcnt r64, r64).

    // Set up: we iterate from i=0 to n-1.
    test %rdi, %rdi
    jle .Lend                 // though n>=1, but safe

    xor %ecx, %ecx            // i = 0 (32-bit is fine for index)
.Lloop:
    // Load a[i]
    mov (%rsi,%rcx,8), %rax   // a[i]
    // popcnt %rax, %rax  -> this instruction is encoded as:
    // f3 48 0f b8 c0  (popcnt %rax,%rax)
    .byte 0xf3, 0x48, 0x0f, 0xb8, 0xc0
    // store to counts[i]
    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .Lloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size popcount, .-popcount
