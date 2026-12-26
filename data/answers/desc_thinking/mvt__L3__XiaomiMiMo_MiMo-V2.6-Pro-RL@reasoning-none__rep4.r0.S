    .text
    .globl mvt
    .type mvt, @function

# x86-64 System V ABI Arguments:
# rdi = n
# rsi = x1 (double*)
# rdx = x2 (double*)
# rcx = y_1 (double*)
# r8  = y_2 (double*)
# r9  = A   (double*)

mvt:
    # Standard prologue (preserve base pointer)
    pushq %rbp
    movq %rsp, %rbp

    # Handle n < 1 edge case
    movq %rdi, %r10          # r10 = loop index i
    cmpq $1, %rdi
    jl .Lmvt_done

    # Calculate base address for y_2 indexed by row i
    # used to avoid recomputing offsets in the loop
    # (We compute &y_2[i] simply by adding i to rcx inside the loop)

.Lmvt_main_loop:
    # --- Setup ---
    movq %r10, %rdi          # rdi = i
    imulq %r9, %rdi          # rdi = i * n
    leaq (%r9,%rdi,8), %r11  # r11 = &A[i, 0] (Pointer to current row)

    # --- Load Accumulators ---
    # x1[i]
    movsd (%rsi,%r10,8), %xmm0
    # x2[i]
    movsd (%rdx,%r10,8), %xmm1
    # y_1 starts at base
    movq %rcx, %rax
    # y_2 starts at base
    movq %r8, %r12

    vxorpd %ymm10, %ymm10, %ymm10  # Acc x1: [0, 0, 0, 0] -> sum of pair products
    vxorpd %ymm11, %ymm11, %ymm11  # Acc x2: [0, 0, 0, 0]
    vxorpd %ymm12, %ymm12, %ymm12  # Acc x2 High lanes carry sums of y2
    vxorpd %ymm13, %ymm13, %ymm13  # Acc x2 Prev lanes carry sums of y2 prev

    movq %rdi, %r13          # r13 = i * n (Length of current row)
    xorq %r14, %r14          # r14 = j (inner index)

.Lmvt_simd_loop:
    cmpq $4, %r13
    jl .Lmvt_tail_check

    # Load 4 doubles of A
    vmovupd (%r11,%r14,8), %ymm0
    # Load 4 doubles of y_1
    vmovupd (%rax,%r14,8), %ymm1
    # Load 4 doubles of y_2
    vmovupd (%r12,%r14,8), %ymm2

    # --- Compute x1 contribution ---
    # Need sum(A * y1). Multiply and add to zmm10.
    vmulpd %ymm1, %ymm0, %ymm3      # ymm3 = A * y1
    vaddpd %ymm3, %ymm10, %ymm10    # Acc += ymm3

    # --- Compute x2 contribution ---
    # Need sum(A_trans * y2). This is effectively a dot product A[i] * y2.
    # We handle this by summing pairs.
    # ymm0: [A0, A1, A2, A3]
    # ymm2: [Y0, Y1, Y2, Y3]
    # Products: [P0, P1, P2, P3]
    # We need sum(P[0:4]) for x2, and we want to preserve A[0:2]*Y[2:4] + A[2:4]*Y[0:2] logic?
    # No. x2 is updated as: x2[i] += Sum(A[k,i] * y2[k]).
    # In our row-major traversal, at row i, we see A[i, k].
    # The contribution to x2[k] from row i is A[i, k] * y2[i].
    # So we need to update vector x2[j:j+4] += A[i, j:j+4] * y2[i].
    # Since y2[i] is a scalar broadcast, we can't just multiply vectors of A * vectors of y2.

    # Correct Logic for x2:
    # x2[j:k] += A[i, j:k] * y2[i].
    # This requires A vector and scalar y2[i].

    # But we are inside the row i loop. We are scanning columns j.
    # Yes, that matches.

    # Let's reload y2[i] (broadcast) once outside.
    # But wait, x2 is updated incrementally.
    # We need to store to x2. But x2 is a distinct array.
    # Must accumulate A[i, j] * y2[i] into x2[j].

    # Optimization Note:
    # The loop structure `x2[j] += A[i,j] * y2[i]` is the transpose multiply.
    # We can't hold x2[k] in registers across columns easily if we jump around rows.
    # However, the problem asks for a single pass?
    # The prompt says "Memory layout... A is n x n... x1, x2...".
    # Usually:
    # for i in 0..n:
    #   for j in 0..n:
    #     x1[i] += A[i,j] * y1[j]
    #     x2[j] += A[i,j] * y2[i]

    # We cannot update x2[j] (memory) every iteration efficiently without scatter or RMW.
    # But we are running 4 columns j at a time.
    # We can Load x2[j:j+4], add A[i, j:j+4] * y2[i], Store x2[j:j+4].

    # Reset ymm numbers/task scope
    
    # Reload A (ymm0) is still there.
    
    # Prepare broadcast y2[i]
    vbroadcastsd (%r8,%r10,8), %ymm4   # ymm4 = y2[i] repeated 4 times
    
    # Load x2[j:j+4]
    vmovupd (%rdx,%r14,8), %ymm6       # ymm6 = x2[j:j+4]
    
    # Calc: x2 += A * y2[i]
    vmulpd %ymm4, %ymm0, %ymm5         # ymm5 = A[i, j:j+4] * y2[i]
    vaddpd %ymm5, %ymm6, %ymm6         # ymm6 += ymm5
    
    # Store x2
    vmovupd %ymm6, (%rdx,%r14,8)
    
    # --- Compute x1 contribution ---
    # x1[i] += Sum(A[i, j:j+4] * y1[j:j+4])
    # A is in ymm0. y1 is in ymm1.
    vmulpd %ymm1, %ymm0, %ymm3         # ymm3 = A * y1
    vaddpd %ymm3, %ymm10, %ymm10       # Accumulate sum
    
    # --- Tail ---
    # We need to handle x1 summation reduction.
    # But x1 is scalar per i.
    # It's safer to accumulate x1 dot product in ymm10 across the row.
    
    addq $4, %r14                     # j += 4
    jmp .Lmvt_simd_loop

.Lmvt_tail_check:
    cmpq %r14, %r13                   # if j == row_len
    je .Lmvt_vec_done

.Lmvt_scalar_loop:
    # Load A[i, j]
    movsd (%r11,%r14,8), %xmm0
    # Load y1[j]
    mulsd (%rax,%r14,8), %xmm0      # xmm0 = A * y1
    addsd %xmm0, %xmm10           # Acc x1 (xmm10 low 64 bits)

    # Load x2[j]
    movsd (%rdx,%r14,8), %xmm6
    # y2[i] is at (%r8,%r10,8)
    movsd (%r8,%r10,8), %xmm4
    mulsd %xmm0, %xmm4            # Wait, %xmm0 is A*y1. Need original A.
    # Reload A
    movsd (%r11,%r14,8), %xmm0
    mulsd %xmm4, %xmm0            # xmm0 = A * y2[i]
    addsd %xmm0, %xmm6
    movsd %xmm6, (%rdx,%r14,8)

    incq %r14
    cmpq %r14, %r13
    jne .Lmvt_scalar_loop

.Lmvt_vec_done:
    # Reduce ymm10 (Acc x1) to scalar
    vextractf128 $1, %ymm10, %xmm1
    vaddpd %xmm1, %xmm10, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # xmm0 is sum(A[y1])

    # Add to x1[i]
    addsd %xmm0, (%rsi,%r10,8)
    
    # Cleanup stack? No, just update loop index and va_arg
    incq %r10                     # i++
    cmpq %r10, %r9                # i == n
    # Wait, r9 is pointer to A, rdj is n?
    # Correct registers:
    # rdi = n. r9 = A. r10 = i.
    # Loop condition: r10 != rdi
    cmpq %rdi, %r10
    jne .Lmvt_main_loop

.Lmvt_done:
    # Paired with 'pushq %rbp' in prologue
    popq %rbp
    ret
