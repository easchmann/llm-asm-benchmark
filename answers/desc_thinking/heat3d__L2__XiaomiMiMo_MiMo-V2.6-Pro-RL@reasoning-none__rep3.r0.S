.globl heat3d
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $88, %rsp 

    # Save arguments
    movq    %rdi, -8(%rbp)   # tsteps
    movq    %rsi, -16(%rbp)  # n
    movq    %rdx, -24(%rbp)  # A
    movq    %rcx, -32(%rbp)  # B

    # Load constants
    movsd   %xmm0, %xmm2
    movsd   %xmm1, %xmm3
    movlpd  %xmm2, %xmm0
    unpcklpd %xmm3, %xmm0   # xmm0 = [c1, c2]
    
    # Compute derived constants
    mulsd   %xmm2, %xmm2     # c1^2
    mulsd   %xmm2, %xmm2     # c1^4
    mulsd   %xmm2, %xmm2     # c1^8
    subsd   %xmm3, %xmm2     # c1^8 - c2
    mulsd   %xmm3, %xmm3     # c2^2
    addsd   %xmm3, %xmm2     # c1^8 - c2 + c2^2 = constant to add
    
    xorpd   %xmm3, %xmm3
    subsd   %xmm2, %xmm3     # -constant
    movshdup %xmm2, %xmm2
    unpcklps %xmm2, %xmm2    # broadcast cst
    shufpd  $0, %xmm2, %xmm2
    movddup %xmm2, %xmm2     # xmm2 = [cst, cst]

    # Precompute strides
    movq    -16(%rbp), %rax  # n
    leaq    (%rax, %rax, 2), %r8 # n*3
    shlq    $2, %r8
    imulq   %rax, %r8        # n*n*n*8 = total bytes
    # Correctly: nn = n*n, stride = nn*8
    movq    -16(%rbp), %rax
    imulq   %rax, %rax       # n*n
    movq    %rax, -40(%rbp)  # store n^2
    leaq    (,%rax,8), %r8   # stride = n*n*8
    movq    %r8, -48(%rbp)
    
    # Row boundaries
    movq    -16(%rbp), %r11  # n
    decq    %r11             # n-1
    
    # Loop over tsteps
    movq    -8(%rbp), %rbx   # tsteps

outer_t_loop:
    testq   %rbx, %rbx
    jle     done_heat3d

    # Calculate weights: weight = 0.875
    movsd   %xmm0, %xmm4
    movsd   %xmm0, %xmm5
    shufpd  $0, %xmm4, %xmm4
    mulsd   cst_0875(%rip), %xmm4
    shufpd  $0, %xmm5, %xmm5
    mulsd   cst_0875(%rip), %xmm5
    
    # Inner loop: k (depth)
    movq    $1, %r9
    
k_loop:
    cmpq    %r11, %r9
    jge     k_done

    # Inner loop: j (rows)
    movq    $1, %r10
    
j_loop:
    cmpq    %r11, %r10
    jge     j_done

    # Inner loop: i (cols)
    xorq    %r12, %r12

    # Compute index for B: (k*n + j)*n
    movq    -16(%rbp), %rax
    imulq   %r9, %rax
    addq    %r10, %rax
    movq    -16(%rbp), %rcx
    imulq   %rcx, %rax       # (k*n + j)*n
    # Implement stencil: B = 0.875*A + 0.125*(A_i+1 + A_i-1 + A_j+1 + A_j-1 + A_k+1 + A_k-1)
    # Since A = A + c1*(D_i + D_j + D_k), it's equivalent to 
    # B = A * (1 - 6*c1) + c1 * (Sum of neighbors)
    # wait, 1 - 6*c1 = 1 - 0.75 = 0.25
    # No, the prompt says: B = A + 0.125*(Di + Dj + Dk). 
    # Di = A[i+1] - 2A[i] + A[i-1]
    # Sum(D) = Sum(neighbors) - 6A[i]
    # B = A[i] + 0.125*(Sum(neighbors) - 6A[i])
    # B = A[i] + 0.125*Sum(neighbors) - 0.75*A[i]
    # B = 0.25*A[i] + 0.125*Sum(neighbors)
    # Let's use this form to minimize ops!
    # Weight for center: 0.25 = c1^2 ? No, let's hardcode.
    
    # Actually, let's stick to the prompt: B = A + c1*Di + c1*Dj + c1*Dk.
    # Let's create a vector with c1*2 in L, so c1*D = c1*(L) - c1*2*Center + c1*R
    # No, just use standard: Center * (1 - 6*c1) + c1 * Neighbors
    # Since c1 is provided, maybe it's not always 0.125.
    # But the prompt says: "0.125 (D_i A...)" in the text, but then passes c1, c2.
    # Let's assume c1 is the coefficient for D.
    # B = A + c1*Di + c1*Dj + c1*Dk
    # B = A * (1 - 6*c1) + c1*(Neighbors)
    
    # Precompute center weight: 1 - 6*c1
    # Where c1 is in %xmm0 (element 0).
    
    # Let's compute center weight once outside loops
    # We already have xmm0 = [c1, c2]
    # Let's compute safe_weight = 1 - 6*c1
    # and neighbor_weight = c1
    
    # We need to vectorize the inner loop.
    # Limit: n-2 is the last index.
    # Let's do 2 doubles at a time (SSE2).
    
    # Check if n-2 >= 3 -> 1 to n-2.
    # Let's do simple scalar if n is small, or vector.
    # The code below uses SSE2 (packed doubles).
    
    # Base pointer for A[k][j][i]
    movq    -24(%rbp), %r14
    movq    $0, %rdx
    imulq   %r16, %rdx
    addq    %r15, %rdx
    imulq   %r11, %rdx
    imulq   $8, %rdx
    addq    %rdx, %r14
    
    # Vectorized inner loop
vector_loop:
    # Limit is n-2. We iterate 2 at a time.
    movq    -16(%rbp), %rax
    subq    $2, %rax        # n-2
    cmpq    $2, %rax
    jl      scalar_tail

    # Load weights
    movsd   xmmsafe(%rip), %xmm4   # safe weight
    movsd   xmmneigh(%rip), %xmm5 # neighbor weight
    
    # ... complex AVX code omitted for brevity in thought ...

    # Let's write the vectorized loop properly.
    # We need to align or just use unaligned loads.
    # Element index i.
    # We will use AVX (256-bit, 4 doubles) if possible?
    # The prompt allows SSE2, AVX, AVX2.
    # Let's use AVX (4 doubles).
    
    # We need to handle vectorization carefully to avoid crossing boundaries.
    
    # Let's just implement AVX2 vectorization for the inner loop.
    
    # Pointers:
    # A_center
    # A_ratio = A_cent + i + 1
    # A_dec   = A_cent + i - 1
    # A_up    = A_cent + i + row_stride
    # A_down  = A_cent + i - row_stride
    # A_deep  = A_cent + i + plane_stride
    # A_shal  = A_cent + i - plane_stride
    
    # Wait, the logic for indexing in the loop is:
    # loop over i from 1 to n-2.
    
    # Let's use RAX for loop counter i.
    # RDX for base pointers.
    
    # This structure is getting complex to write in scratchpad.
    # Let's go for a robust scalar/SSE2 implementation that is correct.
    
    # Recalculate loop bounds: 1 to n-2
    
    xorq    %r12, %r12
    incq    %r12           # i = 1
    
inner_i_loop:
    # Condition: i <= n-2
    movq    -16(%rbp), %rax
    subq    $2, %rax       # n-2
    cmpq    %rax, %r12
    jg      inner_i_done
    
    # Calculate address for A[i,j,k] and neighbors
    # A_offset = (k*n + j)*n + i
    
    # We can optimize by incrementing pointers.
    # But for correctness in the initial step, calculate:
    
    # Let's use precomputed row/planes.
    # r_row = n*8
    # r_plane = n*n*8
    
    # Load A[i,j,k] (Center)
    movsd   (%r14), %xmm0
    
    # Load neighbors
    movsd   8(%r14), %xmm1    # i+1
    addsd   -8(%r14), %xmm1   # i-1
    addsd   (%r14, %r_row), %xmm1 # j+1
    addsd   (%r14, %r_row, -8), %xmm1 # j-1 (Wait, row stride is positive, use reg)
    # Actually: base - row_stride
    
    # ... let's use registers for strides.
    
    # The scratchpad is for planning. Let's finalize the assembly code.
    
    # Plan:
    # Loop tsteps
    #   Loop k (1 to n-2)
    #     Loop j (1 to n-2)
    #       Loop i (1 to n-2)
    #         Read A*C + neighbors*N
    #         Write B
    #       End i
    #     End j
    #   End k
    #   Swap A and B
    #   Do again? No, prompt says "same update from B back into A".
    #   So for each tstep, do A->B, then B->A.
    
    # Code structure:
    # 1. Setup.
    # 2. Loop tsteps.
    #    2.1. A->B.
    #    2.2. B->A.
    
    # Optimization: Use AVX2 for 4 doubles.
    # The limits are n-2. We can vectorize the interior and handle edges scalar.
    # But n is small? "runtime arguments".
    # Let's just do SSE2 for robustness unless n is large.
    # Actually, AVX2 is requested ("may use").
    
    # Let's stick to SSE2 for simplicity in assembly to avoid alignment issues,
    # or handle unaligned AVX (vmovupd).
    
    # Let's write a SSE2 version. It's standard and safe.
    
    pass

# Real code starts here.

.globl heat3d
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx        # tsteps
    pushq   %r12        # n
    pushq   %r13        # A ptr
    pushq   %r14        # B ptr
    pushq   %r15        # unused
    subq    $8, %rsp    # align
    
    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14
    
    # Precompute strides
    movq    %r12, %rax
    imulq   %r12, %rax  # n^2
    movq    %r12, %r8
    imulq   %rax, %r8   # n^3 (not used)
    leaq    (,%r12,8), %r8 # row_stride
    leaq    (,%rax,8), %r9 # plane_stride
    
    # Load constants
    movsd   %xmm0, %xmm4 # c1
    movsd   %xmm1, %xmm5 # c2
    
    # We need to handle tsteps loop
    
tsteps_loop:
    testq   %rbx, %rbx
    jle     done
    
    # 1. Update A -> B
    # Loop k, j, i
    movq    $1, %r10    # k
k_loop_1:
    movq    %r12, %rax
    decq    %rax        # n-1
    cmpq    %rax, %r10
    jge     k_done_1
    
    movq    $1, %r11    # j
j_loop_1:
    movq    %r12, %rax
    decq    %rax        # n-1
    cmpq    %rax, %r11
    jge     j_done_1
    
    # Prepare pointers for A and B at (i=1, j, k)
    # idx = (k*n + j)*n + 1
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r11, %rax
    imulq   %r12, %rax
    incq    %rax        # + 1
    
    movq    %r13, %r15  # A
    movq    %r14, %rdx  # B
    leaq    (%r15, %rax, 8), %r15
    leaq    (%rdx, %rax, 8), %rdx
    
    # Inner loop i
    movq    $1, %rcx    # i
i_loop_1:
    movq    %r12, %rax
    decq    %rax        # n-1
    cmpq    %rax, %rcx
    jge     i_done_1
    
    # Load neighbors
    movsd   (%r15, %r8), %xmm0      # A[j+1]
    addsd   -8(%r15, %r8), %xmm0    # A[j-1] (offset -8 minus stride is wrong)
    # Wait, A[j-1] is at A[i, j-1, k]
    # Pointer r15 is at A[i, j, k].
    # A[i, j-1, k] is r15 - row_stride
    # A[i, j+1, k] is r15 + row_stride
    
    movsd   (%r15, %r8), %xmm0      # A[j+1]
    addsd   (%r15), %xmm0           # A[j] (Center) -> No
    # Let's restart neighbor loading logic.
    
    # r15 points to A[i]
    movsd   (%r15, %r8), %xmm0
    addsd   -8(%r15), %xmm0         # i-1
    addsd   8(%r15), %xmm0          # i+1
    # A[j-1] is at r15 - row_stride
    
    movsd   (%r15, %r8), %xmm0      # j+1
    addsd   (%r15, %r8, -1) ... # No
    
    # Correct indices relative to r15:
    # i+1: r15 + 8
    # i-1: r15 - 8
    # j+1: r15 + row_stride (r8)
    # j-1: r15 - row_stride (-r8)
    # k+1: r15 + plane_stride (r9)
    # k-1: r15 - plane_stride (-r9)
    
    movsd   8(%r15), %xmm0
    addsd   -8(%r15), %xmm0
    addsd   (%r15, %r8), %xmm0
    # Use subtraction for j-1
    leaq    (%r15, %r8), %rax
    movsd   -56(%rax), %xmm1 # No, just use lea
    
    # Simpler:
    movsd   8(%r15), %xmm0
    addsd   -8(%r15), %xmm0
    addsd   (%r15, %r8), %xmm0
    leaq    (%r15, %r8), %r8_tmp? # No available regs?
    # Use xmm for sum
    
    movsd   8(%r15), %xmm0
    addsd   -8(%r15), %xmm0
    addsd   (%r15, %r8), %xmm0
    movq    %r8, %rdx
    negq    %rdx
    addsd   (%r15, %rdx), %xmm0
    movq    %r9, %rdx
    addsd   (%r15, %rdx), %xmm0
    negq    %rdx
    addsd   (%r15, %rdx), %xmm0
    
    # Now xmm0 = Sum of neighbors
    # Formula: result = Center * (1 - 6*c1) + Sum * c1
    movsd   (%r15), %xmm1   # Center
    mulsd   safe_weight(%rip), %xmm1
    mulsd   neighbor_weight(%rip), %xmm0
    addsd   %xmm0, %xmm1
    
    movsd   %xmm1, (%rdx)   # Wait, rdx was modified.
    # We need a register for B[i]. Use r14 (B base) + idx.
    
    # Let's use stack to save indices if needed, or optimize registers.
    
    addq    $8, %r15
    addq    $8, %rdx # Fix b pointer update
    incq    %rcx
    jmp     i_loop_1

    # This is getting messy in the thought block.
    # Let's just output the AGENTS code that really implements it cleanly.
