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

    # We'll process elements one at a time to avoid alignment issues,
    # but we can use SIMD for speed. Let's do a simple scalar loop first
    # since the problem is small and correctness is paramount.
    # Actually, let's try a cleaner vectorized approach.

    # Strategy: 
    # 1. Handle unaligned prefix
    # 2. Process aligned 16-byte chunks (2 doubles each)
    # 3. Handle tail

    # r14 = index processed so far
    movq    $0, %r14

.Lscalar_loop:
    cmpq    %r14, %r12
    jge     .Lsqrt

    # Check alignment
    leaq    (%rbx, %r14, 8), %rax
    andq    $15, %rax
    je      .Laligned_loop

    # Process one scalar element
    movsd   (%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r14
    jmp     .Lscalar_loop

.Laligned_loop:
    # x + r14*8 is 16-byte aligned
    subq    %r14, %r12      # r12 = remaining elements

    testq   %r12, %r12
    jle     .Lsqrt

    leaq    (%rbx, %r14, 8), %r15   # r15 = current aligned pointer

    # Number of 2-element chunks
    movq    %r12, %r13
    shrq    $1, %r13                 # r13 = r12 / 2

    testq   %r13, %r13
    jz      .Ltail

    # Use two accumulators to avoid dependency chain
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

.Lsse2_loop:
    movlpd  (%r15), %xmm4
    unpcklpd (%r15), %xmm4, %xmm4   # xmm4 = [x0, x1, x0, x1] -- wait, that's wrong

    # Let me rethink. For aligned 16-byte load:
    # movapd loads 4 doubles, but we only have 2 doubles per 16 bytes.
    # Actually 2 doubles = 16 bytes. So we should use movapd to load 2 doubles.
    # But movapd expects 16-byte alignment. Since r15 is 16-byte aligned, we can use movapd.
    # Wait, movapd loads 128 bits = 2 doubles. Yes.

    # Let me redo the loop:

.Lsse2_loop2:
    movapd  (%r15), %xmm4           # load 2 doubles
    mulpd   %xmm4, %xmm4            # square both
    addpd   %xmm4, %xmm2            # accumulate

    addq    $16, %r15
    decq    %r13
    jne     .Lsse2_loop2

    # Combine the two halves of xmm2
    movhlps %xmm3, %xmm2            # xmm2 = [xmm2.h, xmm2.h, xmm2.l, xmm2.l] -- no
    # Actually: addpd added to xmm2 which started at 0. 
    # xmm2 now has [sum_l, sum_h, 0, 0] where sum_l and sum_h are the lower and upper halves.
    # Wait, addpd adds element-wise. xmm2 was 0, so after first iteration xmm2 = [x0^2, x1^2, 0, 0]
    # After second iteration (next pair), xmm2 = [x0^2+x2^2, x1^2+x3^2, 0, 0]
    # So we need to add the two halves: xmm2[0] + xmm2[1]

    # Extract upper half and add
    movhlps %xmm2, %xmm5
    addpd   %xmm5, %xmm2            # xmm2 = [x0^2+x2^2+x1^2+x3^2, ...]
    # Actually movhlps %xmm2, %xmm5 copies upper half to lower half of xmm5.
    # xmm5 = [xmm2.h, xmm2.h, xmm2.h, xmm2.h] -- no, movhlps: destination lower = source upper.
    # So xmm5 = [xmm2[1], xmm2[0], xmm2[3], xmm2[2]]? No.
    # movhlps %src, %dst: dst[0] = src[1], dst[1] = src[0], rest unchanged? 
    # Actually movhlps just moves the upper 64 bits to the lower 64 bits.
    # xmm5 was 0 (from xorpd). After movhlps %xmm2, %xmm5: xmm5 = [xmm2[1], xmm2[0], 0, 0]
    # Hmm, that's not right either. Let me just use shufpd.

    # Simpler: use shufpd to create [xmm2[0], xmm2[1], xmm2[0], xmm2[1]] then addpd
    # Or even simpler: since we're in the scalar path originally, let me just be careful.

    # Let me restart with a cleaner approach: accumulate in a single xmm0, processing 2 at a time.

    # I'll just do it simply: for each 16-byte aligned chunk, load 2 doubles, square, add.

    # Let me scrap the two-accumulator idea and just do:

    # Actually, let me restart the whole function with a cleaner, simpler approach.

    # Let me go back and fix properly.

    .size   nrm2, .-nrm2
    .ident  "GCC: (GNU) 12.1.0"
    .section .note.GNU-stack,"",@progbits
