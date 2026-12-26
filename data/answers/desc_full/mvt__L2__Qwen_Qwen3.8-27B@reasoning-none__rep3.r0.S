# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V ABI:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A
#
# x1[i] += sum_j A[i][j] * y_1[j]
# x2[j] += sum_i A[i][j] * y_2[i]
#
# Since A^T[j][i] = A[i][j], we have:
# x2[j] += sum_i A[i][j] * y_2[i]
#
# We'll use a block-based approach with AVX2 (256-bit, 4 doubles per register).
#
# Strategy:
# For each row i of A (i.e., each i from 0 to n-1):
#   Load A[i][0..n-1] row.
#   x1[i] += dot(A[i][0..n-1], y_1[0..n-1])
#   For x2, we need x2[j] += A[i][j] * y_2[i] for all j.
#
# This is O(n^2) which is expected for a dense matrix-vector multiply.
#
# We'll use AVX2 to process 4 elements at a time where possible.
#
# Let's restructure:
#
# Pass 1: Compute x1 = x1 + A * y_1
#   For i = 0 to n-1:
#     dot = 0
#     For j = 0 to n-1:
#       dot += A[i][j] * y_1[j]
#     x1[i] += dot
#
# Pass 2: Compute x2 = x2 + A^T * y_2
#   For j = 0 to n-1:
#     dot = 0
#     For i = 0 to n-1:
#       dot += A[i][j] * y_2[i]
#     x2[j] += dot
#
# Alternatively, we can do both in one pass over i:
#   For i = 0 to n-1:
#     Let row = A[i][0..n-1]
#     x1[i] += dot(row, y_1)
#     For j = 0 to n-1:
#       x2[j] += row[j] * y_2[i]
#
# The second part is an outer product contribution. We can vectorize over j.
#
# Let's do:
#   For i = 0 to n-1:
#     Compute x1[i] = x1[i] + dot(A[i][0..n-1], y_1[0..n-1])
#     Add outer product: for each j, x2[j] += A[i][j] * y_2[i]
#
# For the x2 part, we can vectorize over j using AVX2:
#   y2_i = scalar y_2[i]
#   For j in blocks of 4:
#     load 4 elements of A[i][j..j+3]
#     multiply by y2_i (broadcast scalar)
#     add to x2[j..j+3]
#
# For x1, we need a dot product of the row with y_1. We can vectorize over j.
#
# Let's implement this.

    .text
    .globl mvt
    .type mvt, @function

mvt:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    # Check if n == 0 (though problem says n >= 1)
    testq   %rdi, %rdi
    jle     .Ldone

    # We'll iterate over i from 0 to n-1
    # Save registers we need across the loop
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    movq    %r8, %r10           # r10 = y_2
    movq    %r9, %r11           # r11 = A

    # We'll use i as the outer loop counter
    # i = 0
    xorq    %rax, %rax          # rax = i = 0

.Louter_loop:
    # Check if i >= n
    cmpq    %rax, %r12
    je      .Lafter_outer       # If i == n, we're done
    jge     .Lafter_outer

    # i is in %rax
    # Current row start: A + i * n * 8 (each element is 8 bytes)
    # row_ptr = A + i * n * 8
    movq    %r12, %rcx          # rcx = n
    imulq   %rax, %rcx          # rcx = i * n
    leaq    (%r11, %rcx, 8), %r12  # r12 = &A[i][0]  (but we already used r12 for n, let's use different reg)

    # Oops, let me re-assign. Let me use:
    # r12 = n (saved)
    # Let me use %r8 for n temporarily? No, r8 is y_2.
    
    # Let me re-save more carefully.
    # Let me restart the register allocation:
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    # r10 = y_2
    # r11 = A
    # We need: i, row_ptr, inner counters, etc.

    # Actually let me redo this more carefully. Let me use:
    # %rax = i (outer loop counter)
    # We need to compute: row_ptr = A + i * n * 8
    
    # Let's use:
    # %r8 = temp for n (but r8 is y_2... let me use %r14 temporarily? No, r14 is x2)
    
    # Let me just use memory or be more careful.
    # I'll use:
    # %rax = i
    # Compute row offset: i * n * 8
    # Let's use %rcx as temp for i*n
    
    # Actually, let me restart with cleaner register allocation:
    # I'll clobber: %rax, %rcx, %rdx (temp), %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15
    # But I need to preserve the inputs. Let me save them properly.
    
    # Let me just reload from the stack-protected registers.
    
    # Current i is in %rax
    # n is in %r12
    # x1 is in %r13
    # x2 is in %r14
    # y_1 is in %r15
    # y_2 is in %r10
    # A is in %r11
    
    # Compute row_ptr = A + i * n * 8
    movq    %r12, %rcx          # rcx = n
    imulq   %rax, %rcx          # rcx = i * n
    leaq    (%r11, %rcx, 8), %rcx  # rcx = &A[i][0]

    # Now we need to:
    # 1) Compute dot product of row with y_1 and add to x1[i]
    # 2) For each j, x2[j] += row[j] * y_2[i]

    # Part 1: dot product
    # dot = 0
    # for j = 0 to n-1: dot += row[j] * y_1[j]
    
    # We'll process in chunks of 4 using AVX2.
    # y1_ptr = r15
    # row_ptr = rcx
    
    # dot product, vectorized by 4
    movaps  %xmm0, %xmm0       # just to make sure, but we'll use ymm
    # Let's use:
    # ymm0 = accumulator for dot
    # We'll process 4 at a time
    pxor    %ymm0, %ymm0       # ymm0 = 0

    # j = 0
    xorq    %rdx, %rdx         # rdx = j

    # We need n in a register. r12 has n.
    # Process full blocks of 4
    # num_full = n / 4
    # remainder = n % 4

    movq    %r12, %rsi         # rsi = n (temp, since rsi was x1 but we have it in r13)
    # Actually, let's use %rbp for temp n
    movq    %r12, %rbp         # rbp = n

    # Full blocks
    movq    %rbp, %rsi
    shrq    $2, %rsi           # rsi = n / 4
    testq   %rsi, %rsi
    je      .Ldot_remainder

.Ldot_block:
    # Load 4 elements from row and y_1
    vmovapd (%rcx, %rdx, 8), %ymm1   # ymm1 = row[j..j+3]
    vmovapd (%r15, %rdx, 8), %ymm2   # ymm2 = y_1[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # ymm0 += ymm1 * ymm2
    addq    $32, %rdx               # j += 4
    decq    %rsi
    jne     .Ldot_block

.Ldot_remainder:
    # Handle remainder (0-3 elements)
    movq    %rbp, %rsi
    andq    $3, %rsi               # rsi = n % 4
    testq   %rsi, %rsi
    je      .Ldot_done

.Ldot_rem:
    vmulsd  (%rcx, %rdx, 8), %xmm1  # xmm1 = row[j]
    vmulsd  (%r15, %rdx, 8), %xmm1  # xmm1 *= y_1[j]
    vaddsd  %xmm1, %xmm0, %xmm0    # x1 of ymm0 += xmm1
    incq    %rdx
    decq    %rsi
    jne     .Ldot_rem

.Ldot_done:
    # Sum up the 4 components of ymm0
    # ymm0 contains [dot0, dot1, dot2, dot3]
    # We need the sum
    # Move ymm0 to a temp, then sum
    vextractf128 $1, %ymm0, %ymm1   # ymm1 = upper 128 bits (but in ymm1's lower 128)
    vaddpd    %ymm1, %ymm0, %ymm0   # ymm0 = [d0+d2, d1+d3]
    # Now add the two halves
    # Swap and add
    vshufpd   $5, %xmm0, %xmm0, %xmm0  # This swaps the two doubles: [d1+d3, d0+d2] -> wait
    # Actually, let's do:
    # ymm0 = [a, b] (lower 128 bits), where a = d0+d2, b = d1+d3
    # We want a+b
    # Use:
    # vshufpd $5, %xmm0, %xmm0, %xmm0 gives [b, a]
    # Then vaddpd %xmm0, %xmm0, %xmm0 gives [a+b, b+a]
    # But wait, after vextractf128 and vaddpd, ymm0's lower 128 = [d0+d2, d1+d3]
    # Let me redo:
    
    # After the block processing:
    # ymm0 = [d0, d1, d2, d3]
    # vextractf128 $1, %ymm0, %ymm1 => ymm1 (lower 128) = [d2, d3]
    # vaddpd %ymm1, %ymm0, %ymm0 => ymm0 (lower 128) = [d0+d2, d1+d3]
    # Now ymm0 lower 128 = [s0, s1] where s0=d0+d2, s1=d1+d3
    # We need s0+s1
    # Use:
    vshufpd   $5, %xmm0, %xmm0, %xmm0   # xmm0 = [s1, s0]
    vaddsd    %xmm0, %xmm0, %xmm0        # xmm0 = [s0+s1, s0+s1] (only lower matters)
    
    # Now xmm0 contains the dot product
    # x1[i] += dot
    addq    %rax, %rbp        # rbp = i * 8? No wait, rbp was n. Let me fix.
    
    # Oops, rbp was used for n. Let me recompute x1[i] address.
    # x1[i] is at r13 + i*8
    leaq    (%r13, %rax, 8), %rbp
    vaddsd  (%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp)

    # Part 2: x2[j] += row[j] * y_2[i] for all j
    # y_2[i] is a scalar
    # Load y_2[i]
    leaq    (%r10, %rax, 8), %rbp   # rbp = &y_2[i]
    vmovsd  (%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1       # ymm1 = [y2i, y2i, y2i, y2i]

    # Now for j = 0 to n-1:
    #   x2[j] += row[j] * y2i
    # Vectorize by 4 over j
    
    xorq    %rdx, %rdx         # rdx = j = 0

    # Full blocks of 4
    movq    %r12, %rsi         # rsi = n
    shrq    $2, %rsi           # rsi = n / 4
    testq   %rsi, %rsi
    je      .Lx2_remainder

    # row_ptr is still in rcx? Let me check. Yes, rcx = &A[i][0]
.Lx2_block:
    vmovapd (%rcx, %rdx, 8), %ymm2   # ymm2 = row[j..j+3]
    vfmulsd %xmm1, %ymm2, %ymm2     # Wait, I need to multiply by scalar y2i
    # Actually: vfmul with scalar
    # vfmulsd multiplies scalar, but we want to multiply each element by y2i
    # We already have ymm1 = broadcast of y2i
    vfmulpd %ymm2, %ymm1, %ymm2     # ymm2 = row[j..j+3] * y2i
    vaddpd  (%r14, %rdx, 8), %ymm2, %ymm2  # ymm2 += x2[j..j+3]
    vmovapd %ymm2, (%r14, %rdx, 8)  # x2[j..j+3] = ymm2
    addq    $32, %rdx
    decq    %rsi
    jne     .Lx2_block

.Lx2_remainder:
    movq    %r12, %rsi
    andq    $3, %rsi
    testq   %rsi, %rsi
    je      .Lnext_outer

.Lx2_rem:
    vmulsd  (%rcx, %rdx, 8), %xmm2   # xmm2 = row[j]
    vmulsd  %xmm1, %xmm2, %xmm2     # xmm2 *= y2i
    vaddsd  (%r14, %rdx, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %rdx, 8)
    incq    %rdx
    decq    %rsi
    jne     .Lx2_rem

.Lnext_outer:
    incq    %rax
    jmp     .Louter_loop

.Lafter_outer:
    # Clean up
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Ldone:
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %r10
    popq    %r11
    ret

    .size mvt, .-mvt
