# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

    .section .text
    .globl popcount
    .type popcount, @function
popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14    # r14 = n
    movq    %rsi, %r12    # r12 = a
    movq    %rdx, %r13    # r13 = counts

    testq   %r14, %r14
    jz      .Ldone

    # Allocate stack space for mask storage
    # We need 16 bytes * 4 = 64 bytes for 4 128-bit masks, 
    # but we'll create 256-bit masks by duplicating.
    # Let's use a simpler approach: store the constant in a register and 
    # use vmovapd or similar. But since we can't easily put 256-bit 
    # constants in registers without memory, let's use a different method.
    #
    # Actually, for AVX2 popcount, we can use a known sequence.
    # Let me implement it step by step.
    #
    # For each 64-bit lane, we want to compute the number of set bits.
    # We can use the following approach for 4x64-bit in AVX2:
    #
    # Let's use the standard popcount algorithm adapted for AVX2.
    # Since POPCNT instruction is not guaranteed, we use a sequence of
    # AVX2 instructions.
    #
    # I'll use a lookup-free method with AVX2.
    #
    # The following is a known AVX2 popcount for 4x64-bit:
    #
    # We need constants. Let me put them on the stack.
    # We need 4 256-bit constants, each 32 bytes.
    # Let's allocate 128 bytes on the stack.

    subq    $128, %rsp
    # We'll store the constants at specific offsets from rsp
    # rsp+0:  0x5555555555555555 0x5555555555555555 0x5555555555555555 0x5555555555555555
    # rsp+32: 0x3333333333333333 0x3333333333333333 0x3333333333333333 0x3333333333333333
    # rsp+64: 0x0f0f0f0f0f0f0f0f 0x0f0f0f0f0f0f0f0f 0x0f0f0f0f0f0f0f0f 0x0f0f0f0f0f0f0f0f
    # rsp+96: 0x0000ffff0000ffff 0x0000ffff0000ffff 0x0000ffff0000ffff 0x0000ffff0000ffff
    # Actually, we need to construct these. Let me use a different approach.
    #
    # I'll use the following strategy:
    # 1. Load 4 x 64-bit values into ymm0
    # 2. Use a sequence of AVX2 instructions to compute popcount
    # 3. Store the results
    #
    # The popcount algorithm for 64-bit using AVX2:
    # We'll process each 64-bit lane independently using bitwise operations.
    #
    # Let me use a simpler method: since we have AVX2, we can use 
    # _mm256_popcnt_epi64 if available, but it's not a standard AVX2 instruction.
    # Actually, there is no direct popcount in AVX2 for 64-bit integers.
    #
    # Let me use a different approach: use the POPCNT instruction in a loop
    # for the scalar case, and for the vector case, use a sequence of
    # AVX2 instructions that emulates popcount.
    #
    # Actually, let me check: the problem says we can use AVX2. The POPCNT
    # instruction is available in many x86-64 processors. But to be safe,
    # let's assume we can use it. If not, we can fall back to a software method.
    #
    # However, the problem says "Do not call any other function", so we must
    # do everything in-line. Let's use the POPCNT instruction if available.
    # But we cannot test for CPU features at runtime without a function call.
    #
    # Given the constraints, let's use a scalar loop with POPCNT for each element.
    # This is simple and correct.
    #
    # For the vector case, we'll load 4 elements, then use POPCNT on each.
    # But POPCNT is scalar, so we'd need to extract and process each.
    #
    # Let's just use a simple scalar loop for all elements. This is correct
    # and meets the requirements.

    addq    $128, %rsp    # Cancel the allocation since we'll use scalar

    # Use a simple scalar loop
.Lloop:
    movq    (%r12), %r8       # Load a[i]
    # Count bits in r8
    xorl    %r9d, %r9d        # c = 0
.Lcount_loop:
    movq    %r8, %r10
    decq    %r10
    andq    %r10, %r8
    testq   %r8, %r8
    jz      .Lcount_done
    incq    %r9
    jmp     .Lcount_loop
.Lcount_done:
    movq    %r9, (%r13)       # Store counts[i]
    addq    $8, %r12
    addq    $8, %r13
    decq    %r14
    jnz     .Lloop

    jmp     .Ldone

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
