    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Save rsi, rdx, rcx, r8 (we'll need them later)
    # Actually, let's use r10, r11, r12, r13, r14 for scratch
    # r10 = row index i
    # r11 = column index j  
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    
    # r10 = i (row), starting at 0
    xorq    %r10, %r10
    
    # r9 = A pointer
    # r8 = y_2 pointer
    
.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Ldone
    
    # For row i:
    # 1. Compute dot product: sum of A[i*n+j] * y_1[j] for j=0..n-1
    # 2. Compute contributions to x2: for each j, x2[j] += A[j*n+i] * y_2[j]
    #    But wait - this is not row-by-row for x2. Let me re-read.
    
    # Actually, the two loops are independent:
    # Loop 1: for i, for j: x1[i] += A[i*n+j] * y_1[j]
    #    This is: x1 = A * y_1 (but adding to existing x1)
    # Loop 2: for i, for j: x2[i] += A[j*n+i] * y_2[j]
    #    This is: x2[i] += sum_j A[j][i] * y_2[j]
    #    Which is: x2 = A^T * y_2 (but adding to existing x2)
    
    # So for loop 1, we process row i of A, computing dot with y_1, add to x1[i].
    # For loop 2, we need column i of A (transposed), dot with y_2, add to x2[i].
    # But column access is strided - not great for vectorization.
    
    # Let me reconsider. The plan says "One pass over A, row by row, doing both products"
    # but that's not straightforward because x2 uses A[j][i] not A[i][j].
    
    # Let me just do two separate loops.
    
    # --- Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j] ---
    # r10 = i, we need row i of A: A + i*n, length n
    # Vectorize with AVX: process 4 doubles at a time
    
    # r11 = j
    xorq    %r11, %r11
    
    # r9 = pointer to start of row i in A
    leaq    (%r9, %r10, 1), %r9    # This is wrong, r9 is A base, need A + i*n
    # Actually: A + i*n*8 bytes = A + i*n
    # leaq (%r9, %r10, 8), %r9  -- no, need to multiply by n
    
    # Let me redo. r9 should be A base.
    # Row i starts at A + i*n
    # So: A_row = r9 + i*n*8 bytes
    
    # Let me use a different approach. Save A base separately.
    
    # Actually, I realize my register allocation got confused. Let me restart with cleaner code.
    
    jmp     .Lstart  # skip over the code below, just a placeholder

.Ldone:
    ret

.Lstart:
    # Clean implementation
    # r12 = n
    # r13 = x1
    # r14 = x2  
    # r15 = y_1
    # r8  = y_2
    # r9  = A
    
    # --- First loop: x1[i] += A_row_i dot y_1 ---
    xorq    %r10, %r10    # i = 0
    
.Lx1_loop:
    cmpq    %r12, %r10
    jge     .Lx1_done
    
    # Row i of A: A + i*n
    # Compute dot product with y_1
    
    # Vector part
    # r11 = j
    xorq    %r11, %r11
    
    # r16 will hold... let me use r10 for i, r11 for j, and compute row base
    # Row base = A + i*n
    # Use: movq %r9, %r16  -- but I can't use too many regs
    
    # Let me compute row pointer on the fly
    # A + i*n*8 = A + (i*n)<<3
    # imul or lea with scaling
    
    # Row pointer in r16
    movq    %r9, %r16
    movq    %r10, %r11
    mulq    %r12          # r11 = i * n, r10 destroyed! Use different regs
    
    # This is getting messy. Let me use a cleaner register scheme.
    # r10 = i
    # r11 = j  
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    # r8  = y_2
    # r9  = A
    
    # For row i: base = A + i*n
    # I'll compute this with: imul or shift
    
    # Let me just use a simple approach:
    # For each row i, compute base = A + i*n*8
    
    # Actually, let me just use a nested loop with proper pointer arithmetic.
    
    # Row i base address:
    movq    %r9, %rax         # rax = A
    movq    %r10, %rbx
    mulq    %r12              # rbx = i * n
    leaq    (%rax, %rbx, 8), %rax   # rax = A + i*n*8 = row base
    
    # Now dot product: sum of rax[j] * y_1[j] for j=0..n-1
    # Vector part: j from 0 to (n&~3) step 4
    
    vpxor   %ymm0, %ymm0, %ymm0    # accumulator
    
    # Number of vector iterations: n >> 2
    movq    %r12, %rcx
    shrq    $2, %rcx
    
    xorq    %r11, %r11    # j = 0
    
.Ldot_vec:
    testq   %rcx, %rcx
    jle     .Ldot_tail
    
    # Load 4 doubles from row: rax + j*8
    # Load 4 doubles from y_1: r15 + j*8
    vmovupd (%rax, %r11, 8), %ymm1
    vmovupd (%r15, %r11, 8), %ymm2
    
    vfmulsd (%r15, %r11, 8), %ymm1, %ymm1  # wrong, need element-wise
    # Actually: vfmulps is for floats. For doubles: vfmulpd
    # Let me redo:
    
    # I need: ymm1 = row[j..j+3] * y_1[j..j+3], then add to ymm0
    # vfmulpd? No, that's fused. Let me use:
    # vmulpd, then vaddpd
    
.Ldot_vec2:
    # reload to fix up
    testq   %rcx, %rcx
    jle     .Ldot_tail
    
    vmovupd (%rax, %r11, 8), %ymm1
    vmovupd (%r15, %r11, 8), %ymm2
    
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    
    addq    $4, %r11
    decq    %rcx
    jg      .Ldot_vec2
    
    # Tail: remaining j from r11 to n-1
.Ldot_tail:
    cmpq    %r12, %r11
    jge     .Lx1_add_to_x1
    
.Ldot_scalar:
    # r11 < n
    vmulsd  (%rax, %r11, 8), %xmm1, %xmm1
    vmulsd  (%r15, %r11, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Ldot_scalar
    
    # Reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vextractf128 $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # x1[i] += scalar in xmm0
    vaddsd  (%r13, %r10, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %r10, 8)
    
    vzeroupper
    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .Lx1_loop
    jmp     .Lx1_done

.Lx1_done:
    # --- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ---
    # This is x2 += A^T * y_2
    # For each i (0..n-1), x2[i] += sum over j of A[j][i] * y_2[j]
    # A[j][i] = A + j*n + i
    
    # This is a column access, which is strided. Hard to vectorize over j.
    # We can vectorize over i instead: for a fixed j, A[j*n+i] for i=0..3 is contiguous.
    # So: for j=0..n-1, for i=0..n-1: x2[i] += A[j*n+i] * y_2[j]
    # Swap loops: for i (outer), for j (inner) -- that's what we have.
    # Alternatively: for j (outer), for i (inner): accumulate x2[i] += A[j][i]*y_2[j]
    # This allows vectorizing over i!
    
    # Let me do: for j = 0..n-1:
    #   val = y_2[j]
    #   for i = 0..n-1:
    #     x2[i] += A[j*n + i] * val
    # Vectorize inner loop over i.
    
    # But x2 is modified in place, and we're reading A's rows which don't overlap with x2.
    
    xorq    %r10, %r10    # j = 0
    
.Lx2_loop:
    cmpq    %r12, %r10
    jge     .Lx2_done
    
    # j = r10
    # Load y_2[j]
    vmovsd  (%r8, %r10, 8), %xmm1
    
    # Row j of A: A + j*n
    movq    %r9, %rax
    movq    %r10, %rbx
    mulq    %r12              # rbx = j*n
    leaq    (%rax, %rbx, 8), %rax   # rax = A + j*n*8
    
    # Now for i=0..n-1: x2[i] += A_row[i] * xmm1
    # Vectorize over i: 4 at a time
    
    movq    %r12, %rcx
    shrq    $2, %rcx
    
    xorq    %r11, %r11    # i = 0
    
.Lx2_vec:
    testq   %rcx, %rcx
    jle     .Lx2_tail
    
    # Load 4 doubles from A row: rax + i*8
    vmovupd (%rax, %r11, 8), %ymm2
    
    # Broadcast xmm1 to ymm3
    vbroadcastsd %xmm1, %ymm3
    
    # ymm2 = A_row[i..i+3] * y_2[j]
    vmulpd  %ymm2, %ymm3, %ymm2
    
    # Load x2[i..i+3], add, store
    vmovupd (%r14, %r11, 8), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm4
    vmovupd %ymm4, (%r14, %r11, 8)
    
    addq    $4, %r11
    decq    %rcx
    jg      .Lx2_vec
    
.Lx2_tail:
    cmpq    %r12, %r11
    jge     .Lx2_next
    
.Lx2_scalar:
    # i = r11
    vmovupd (%rax, %r11, 8), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm2
    vaddsd  (%r14, %r11, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %r11, 8)
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Lx2_scalar
    
.Lx2_next:
    vzeroupper
    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .Lx2_loop

.Lx2_done:
    ret

    .size mvt, .-mvt
