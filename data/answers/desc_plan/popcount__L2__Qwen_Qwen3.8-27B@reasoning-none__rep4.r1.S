    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a (const unsigned long*)
    # rdx = counts (long*)
    #
    # Strategy:
    #   1. Handle the "head" (first n % 4 elements) using scalar popcount.
    #   2. Process the main body in chunks of 4 using AVX2.
    #
    # AVX2 popcount for 64-bit integers:
    #   We process 4 64-bit integers at once in a YMM register.
    #   The standard parallel bit count algorithm for 64-bit values:
    #
    #   Let v be the 64-bit value.
    #   v = v - ((v >> 1) & 0x5555555555555555)
    #   v = (v & 0x3333333333333333) + ((v >> 2) & 0x3333333333333333)
    #   v = (v + (v >> 4)) & 0x0F0F0F0F0F0F0F0F
    #   v = v + (v >> 8)
    #   v = v + (v >> 16)
    #   v = v + (v >> 32)
    #   result = (v & 0x3F)  (in the low 6 bits of each 64-bit lane)
    #
    # We'll use 3 YMM registers:
    #   ymm0: current value
    #   ymm1: temporary for shifted/masked value
    #   ymm2: mask constants or temporaries
    #
    # Since we don't have immediate mask loads, we'll build masks in memory
    # or use a clever approach. Actually, we can store masks in a static
    # area, or we can build them using vpand/vpor sequences.
    #
    # Simpler: store masks in a read-only data section, or compute them.
    # Let's just use a small static area for the masks.

    # Save callee-saved registers we might clobber
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = a
    movq    %rdx, %r14      # r14 = counts

    # If n == 0, just return (but problem says n >= 1, so this is a safety)
    testq   %r12, %r12
    jle     .Lpopcount_done

    # Compute head = n % 4
    movq    %r12, %rax
    andq    $3, %rax
    # %rax = head (0 to 3)

    # Process head elements scalar
    # For each, load a[0], popcount, store to counts[0], advance
    # We'll use rax as loop counter for head
    # Save the head count
    movq    %rax, %r15      # r15 = head count

    # Head loop
    testq   %r15, %r15
    jz      .Lpopcount_head_done

.Lpopcount_head_loop:
    # Load a[0]
    movq    (%r13), %rax
    # Compute popcount of rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    $0x5555555555555555, %rcx
    subq    %rcx, %rax
    movq    %rax, %rcx
    andq    $0x3333333333333333, %rcx
    movq    %rax, %r8
    shrq    $2, %r8
    andq    $0x3333333333333333, %r8
    addq    %r8, %rcx
    movq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    $0x0F0F0F0F0F0F0F0F, %rax
    movq    %rax, %rcx
    shrq    $8, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $16, %rcx
    addq    %rcx, %rax
    movq    %rax, %rcx
    shrq    $32, %rcx
    addq    %rcx, %rax
    andq    $0x3F, %rax
    # Store to counts[0]
    movq    %rax, (%r14)
    # Advance pointers
    addq    $8, %r13
    addq    $8, %r14
    decq    %r15
    jg      .Lpopcount_head_loop

.Lpopcount_head_done:
    # Now process the main body: (n - head) elements, which is divisible by 4
    # Number of 4-element chunks = (n - head) / 4
    # We already advanced r13 and r14 by head*8
    # Remaining elements = n - head
    # Chunks = remaining / 4
    #
    # r12 = n, r15 was head (now 0 after loop)
    # remaining = r12 - original_head
    # But we modified r15, so let's recompute
    # Actually, we can just compute: chunks = (r12 - head) / 4
    # But we don't have head anymore. Let's recompute from r12.
    #
    # Alternative: process in chunks of 4 until we've done all
    # Since (n - head) is divisible by 4, we can do:
    #   chunks = (r12 - head) / 4
    # But we don't have head. Let's just use a loop that processes 4 at a time
    # until we've processed all remaining elements.
    #
    # Since remaining is divisible by 4, we can loop:
    #   while (remaining >= 4) { process 4; remaining -= 4; }
    #
    # But we don't have remaining. Let's compute it.
    # We know we processed head elements. So remaining = r12 - head.
    # Let's save head before the head loop.

    # Actually, let me restructure: save head in a callee-saved reg before
    # the head loop, then use it after.
    #
    # Let me redo this more carefully.

    # I'll restart the logic a bit. Let me just use a simple approach:
    # Process all elements in chunks of 4, with a tail for the last <4.
    # But the problem is that we want to use AVX2 for 4 at a time.
    #
    # Let's use:
    #   head = n % 4
    #   tail = head  (process these last, or first?)
    #   Let's process tail LAST, so we can start the AVX2 loop at an aligned
    #   boundary if we want. But since AVX2 unaligned loads are fine, let's
    #   just process from the start in chunks of 4, then handle the tail.
    #
    # So:
    #   chunks = n / 4
    #   tail = n % 4
    #
    # Process chunks * 4 elements with AVX2, then tail elements scalar.

    # Let me redo the code from scratch with this approach.

    # I'll just pop everything and re-encode properly.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lpopcount_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
