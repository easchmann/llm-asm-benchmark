    .file   "nrm2.S"
    .text
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # System V: rdi = n, rsi = x
    # return in xmm0

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %rbx      # rbx = x

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0    # xmm0 = 0.0

    # Check if we have any elements
    testq   %r12, %r12
    jle     .Lsqrt

    # We'll process elements using SIMD where possible.
    # Strategy:
    # 1. Handle unaligned prefix (up to 15 bytes)
    # 2. Process aligned 16-byte chunks (2 doubles each)
    # 3. Handle tail (0 or 1 element)

    # r14 = index processed so far
    movq    $0, %r14

    # Handle unaligned prefix: process elements one by one until aligned
.Lscalar_prefix:
    cmpq    %r14, %r12
    jge     .Lsqrt

    leaq    (%rbx, %r14, 8), %rax
    andq    $15, %rax
    je      .Laligned_loop

    # Process one scalar element
    movsd   (%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r14
    jmp     .Lscalar_prefix

.Laligned_loop:
    # Now x + r14*8 is 16-byte aligned
    subq    %r14, %r12      # r12 = remaining elements

    testq   %r12, %r12
    jle     .Lsqrt

    leaq    (%rbx, %r14, 8), %r15   # r15 = current aligned pointer

    # Number of 2-element (16-byte) chunks
    movq    %r12, %r13
    shrq    $1, %r13                 # r13 = r12 / 2

    testq   %r13, %r13
    jz      .Ltail

.Lsse2_loop:
    movapd  (%r15), %xmm1           # load 2 doubles
    mulpd   %xmm1, %xmm1            # square both
    addpd   %xmm1, %xmm0            # accumulate

    addq    $16, %r15
    decq    %r13
    jne     .Lsse2_loop

.Ltail:
    # Check if there's one remaining element
    # r12 is the remaining count, r14 + (original r12 - r12) = current index
    # Actually, after the aligned loop, r12 still holds the remaining count from before
    # Let's recompute: we started with r12 elements, processed (r12 - r13*2) at the start (scalar prefix)
    # Then in aligned loop, we processed r13*2 elements
    # So remaining = original_n - scalar_processed - r13*2
    # But we modified r12. Let's track differently.

    # Let's restructure: after scalar_prefix, r14 = number processed so far
    # Then r12 = n - r14 (remaining)
    # In aligned loop, we process min(r12, (r12/2)*2) = r12 - (r12 % 2)
    # So after aligned loop, remaining = r12 % 2

    # Let's compute remaining tail
    movq    %r12, %r13              # r13 = remaining before aligned loop
    andq    $1, %r13                # r13 = r12 % 2 (0 or 1)
    testq   %r13, %r13
    jz      .Lcombine

    # Process the last single element
    leaq    (%rbx, %r14, 8), %r15
    addq    $16, %r15, %r15         # skip the aligned chunks... wait, this is getting messy

    # Let me redo the tail handling more carefully
    # After .Laligned_loop, we've processed all full 16-byte chunks
    # The pointer r15 has been advanced by 16*r13_original bytes
    # But we need to know if there's one more element

    # Actually, let's use a simpler approach for the tail:
    # total_processed = r14 (from prefix) + (r13_in_aligned * 2)
    # But we overwrote r13. Let's save it.

    # I'll restart with a cleaner implementation.

    .size   nrm2, .-nrm2
    .ident  "GCC: (GNU) 12.1.0"
    .section .note.GNU-stack,"",@progbits
