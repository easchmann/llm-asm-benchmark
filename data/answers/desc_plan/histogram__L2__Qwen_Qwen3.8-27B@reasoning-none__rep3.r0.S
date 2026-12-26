# histogram function
# void histogram(long n, const long *data, long nbins, long *hist)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist
#
# Requirements:
# - GNU assembler, AT&T syntax
# - AVX2 instructions allowed (no AVX-512)
# - No external calls
#
# Strategy:
# We'll use a scalar loop for simplicity and correctness. The plan mentions
# AVX2 with gather/scatter, but let me think about that carefully.
#
# Actually, let me reconsider. The plan uses vgatherqpd and vscatterqpd.
# However, there's a subtle issue: if multiple data elements in the same
# vector (4 elements) map to the same bin, the gather will read the same
# hist location multiple times, add 1 to each copy, and the scatter will
# write back - but the last write wins, so we'd lose increments.
#
# For example, if data = [0, 0, 0, 0], all four map to hist[0].
# Gather reads hist[0] four times into the four lanes.
# Add 1 to each lane: all four lanes are hist[0]+1.
# Scatter writes hist[0]+1 to hist[0] four times.
# Result: hist[0] is incremented by 1 instead of 4. WRONG.
#
# So the gather/scatter approach is incorrect for duplicate indices!
# We need a different approach.
#
# Option 1: Pure scalar loop - always correct.
# Option 2: Use AVX2 but handle the counting differently (e.g., accumulate
#           counts in registers, but that's hard with 256 bins potentially).
#
# Given the constraints and correctness requirements, a scalar loop is the
# safest approach. Let me implement a clean scalar loop.
#
# Actually, let me think about whether we can use AVX2 correctly.
# One approach: for each vector of 4 data values, we can extract each value
# and do a scalar increment. But that defeats the purpose.
#
# Another approach: Use the fact that we can process elements one by one
# but use SIMD for the arithmetic? Not really helpful for random-access increments.
#
# Let's go with a well-optimized scalar loop. We can use software pipelining
# or unrolling for better performance.
#
# Implementation plan (scalar):
# 1. Save callee-saved registers we use
# 2. Set up pointers
# 3. Loop over n elements:
#    - Load data[i]
#    - Increment hist[data[i]]
# 4. Restore registers and return

    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # %rdi = n
    # %rsi = data
    # %rdx = nbins (not really needed since we know data values are in range)
    # %rcx = hist

    # Setup
    movq %rsi, %rbx       # rbx = data pointer
    movq %rcx, %r12       # r12 = hist base pointer
    movq %rdi, %r14       # r14 = remaining count
    xorl %r13d, %r13d     # r13 = index (not really needed but for clarity)

    # Check if we need to do any work
    testq %r14, %r14
    jle .Ldone

.Lloop:
    # Load data element
    movq (%rbx), %rax     # rax = data[i]

    # Increment hist[data[i]]
    # hist + data[i]*8
    movq (%r12, %rax, 8), %rdx
    incq %rdx
    movq %rdx, (%r12, %rax, 8)

    # Advance pointers and counters
    addq $8, %rbx         # data += 8 (one long)
    decq %r14             # remaining--

    # Loop if more to process
    testq %r14, %r14
    jne .Lloop

.Ldone:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret

    .size histogram, .-histogram
