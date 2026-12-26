    .text
    .globl popcount
    .type popcount, @function

popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # rdi = n
    # rsi = a
    # rdx = counts

    testq %rdi, %rdi
    jle .Ldone

    # We'll use a loop over elements.
    # For each element, compute popcount using tzcnt-style or __builtin_popcountll.
    # But we can use the hardware POPCNT instruction (BMI1).
    # Since we're allowed SSE2/AVX/AVX2 but not specified BMI1, let's check.
    # The problem says "You may use SSE2, AVX and AVX2 instructions."
    # POPCNT is not SSE/AVX, it's a separate instruction. Let me check if it's available.
    # On x86-64 Linux, POPCNT is part of BMI1 extension. It might not be guaranteed.
    # Let me implement popcount manually or use a lookup table approach.
    # Actually, let's use the standard algorithm: popcount via bit tricks.
    # Or we can use a simple loop with v &= v-1 and count.

    # Let's use a simple approach: for each element, use a while loop with v &= v-1.
    # This matches the given C code exactly.

    movq %rdi, %rcx        # rcx = n (counter)
    movq %rsi, %rax        # rax = pointer to current a element
    movq %rdx, %r8         # r8 = pointer to current counts element
    movq $0, %r9           # r9 = current popcount (unused in this approach)

.Lloop_start:
    movq (%rax), %r9       # r9 = a[i]
    movq $0, %r10          # r10 = count = 0

    testq %r9, %r9
    je .Lstore_count

.Lpopcount_loop:
    leaq -1(%r9), %r11     # r11 = r9 - 1
    andq %r11, %r9         # r9 &= r9 - 1
    incq %r10              # count++
    testq %r9, %r9
    jne .Lpopcount_loop

.Lstore_count:
    movq %r10, (%r8)       # counts[i] = count

    addq $8, %rax          # a++
    addq $8, %r8           # counts++
    decq %rcx              # n--
    testq %rcx, %rcx
    jne .Lloop_start

.Ldone:
    ret
    .size popcount, .-popcount
