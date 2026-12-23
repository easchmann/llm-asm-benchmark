    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Arguments (System V x86-64):
    #   rdi = n
    #   rsi = A
    #   rdx = u1
    #   rcx = v1
    #   r8  = u2
    #   r9  = v2
    #   xmm0 = alpha
    #   xmm1 = beta
    #   [rsp+8]  = w
    #   [rsp+16] = x
    #   [rsp+24] = y
    #   [rsp+32] = z

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx    # Wait, we need to save rbx. Let me redo this properly.

    # Let me redo the prologue properly
    # We need to save: rbx, r12, r13, r14, r15
    # That's 5 registers = 40 bytes
    # Let me start over with the complete function

    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $0, %rsp   # alignment padding if needed (already aligned)

    # Load w, x, y, z from stack
    # After pushing 5 regs (40 bytes), the original [rsp] is now at [rsp+40]
    # w = [rsp+40+8]  = [rsp+48]
    # x = [rsp+40+16] = [rsp+56]
    # y = [rsp+40+24] = [rsp+64]
    # z = [rsp+40+32] = [rsp+72]
    movq    48(%rsp), %r10    # w
    movq    56(%rsp), %r11    # x
    movq    64(%rsp), %rbx    # y
    movq    72(%rsp), %r12    # z

    # n in rdi, A in rsi, u1 in rdx, v1 in rcx, u2 in r8, v2 in r9
    # alpha in xmm0, beta in xmm1

    # Save alpha and beta to memory or keep in registers
    # We'll keep alpha in xmm0 and beta in xmm1, but we need them later
    # Let's store them on the stack to be safe, or use extra ymm registers
    # Actually, let's store alpha and beta on the stack
    movsd   %xmm0, 80(%rsp)   # save alpha
    movsd   %xmm1, 88(%rsp)   # save beta
    subq    $16, %rsp          # make room for these

    # Now stack layout:
    # [rsp+0]  = alpha (8 bytes)
    # [rsp+8]  = beta (8 bytes)
    # [rsp+24] = saved r15
    # [rsp+32] = saved r14
    # [rsp+40] = saved r13
    # [rsp+48] = saved r12
    # [rsp+56] = saved rbx
    # [rsp+64] = w
    # [rsp+72] = x
    # [rsp+80] = y
    # [rsp+88] = z

    # Wait, let me recompute. After push 5 regs (40 bytes) and subq $16 (16 bytes):
    # Total offset from original rsp = 56 bytes
    # Original [rsp+8] is now at [rsp+56+8] = [rsp+64]
    # Original [rsp+16] is now at [rsp+56+16] = [rsp+72]
    # Original [rsp+24] is now at [rsp+56+24] = [rsp+80]
    # Original [rsp+32] is now at [rsp+56+32] = [rsp+88]

    # Let me just reload them to be safe:
    movq    64(%rsp), %r10    # w
    movq    72(%rsp), %r11    # x
    movq    80(%rsp), %rbx    # y
    movq    88(%rsp), %r12    # z
    movsd   %xmm0, 0(%rsp)    # alpha
    movsd   %xmm1, 8(%rsp)    # beta

    # rdi = n
    # Let's compute n4 = n & -4 (largest multiple of 4 <= n)
    andq    $-4, %rdi, %r15   # r15 = n & -4
    # r14 will be row index (0 to n-1)
    # rax will be column index (0 to n-1)
    # r13 will point to current row of A

    # Step 1: Update A
    # for each row i (0 to n-1):
    #   for each col j: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]

    # Vector part: process 4 doubles at a time
    # Use ymm registers for 256-bit ops

    # Let me think about this more carefully.
    # A is n x n row-major. A[i][j] is at A + i*n*8 + j*8
    # For each row i, we need to update all n elements.

    # Step 1: Update A
    # For row i:
    #   load u1[i], u2[i] (scalars)
    #   broadcast them
    #   for j in 0..n-1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]

    # Vector: process 4 j's at a time
    # ymm0 = v1[j..j+3]
    # ymm1 = v2[j..j+3]
    # ymm2 = broadcast u1[i]
    # ymm3 = broadcast u2[i]
    # ymm4 = A row j..j+3
    # result = A + u1*v1 + u2*v2

    # Let's use a different register mapping:
    # ymm0: u1[i] broadcast
    # ymm1: u2[i] broadcast
    # ymm2: v1[j..j+3]
    # ymm3: v2[j..j+3]
    # ymm4: A[i][j..j+3]
    # ymm5: temporary

    # Actually, let me just write it step by step.

    # Step 1: Update A
    # i loop: 0 to n-1
    xorq    %r14, %r14          # row index i = 0
    cmpq    %r14, %rdi
    je      .Lend_step1
.Lstep1_loop:
    # i = r14
    # A row starts at rsi + i*n*8
    # Compute A row pointer: r13 = rsi + r14 * n * 8
    # n is in rdi
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = i * n
    imulq   $8, %rax            # rax = i * n * 8
    leaq    (%rsi, %rax), %r13  # r13 = A row pointer

    # Load u1[i] and u2[i]
    # u1 = rdx, u2 = r8
    movsd   8(%rdx, %r14, 1), %xmm0   # Wait, u1 is array of doubles, so element i is at rdx + i*8
    # Actually: u1[i] is at rdx + i*8
    movsd   8*(%r14)(%rdx), %xmm0     # This syntax is wrong. Let me use:
    # movsd  (%rdx, %r14, 8), %xmm0

    # Let me use explicit indexing
    movq    %r14, %rax
    shlq    $3, %rax            # rax = i * 8
    movsd   (%rdx, %rax), %xmm0  # xmm0 = u1[i]
    movsd   (%r8, %rax), %xmm1   # xmm1 = u2[i]

    # Broadcast to ymm
    vmovsd  %xmm0, %ymm0
    vmovsd  %xmm1, %ymm1

    # Now iterate j from 0 to n-1, 4 at a time
    xorq    %rax, %rax          # j = 0
    # r15 = n & -4
    cmpq    %rax, %r15
    je      .Lstep1_tail_start
.Lstep1_vec:
    # j = rax, process 4 elements
    # v1[j..j+3] at rcx + j*8
    vmovupd (%rcx, %rax, 8), %ymm2   # ymm2 = v1[j..j+3]
    vmovupd (%r9, %rax, 8), %ymm3    # ymm3 = v2[j..j+3]

    # Compute u1*v1 and u2*v2
    vmulpd  %ymm0, %ymm2, %ymm4      # ymm4 = u1[i] * v1[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm5      # ymm5 = u2[i] * v2[j..j+3]

    # A[i][j..j+3] at r13 + j*8
    vmovupd (%r13, %rax, 8), %ymm6   # ymm6 = A[i][j..j+3]

    # A = A + u1*v1 + u2*v2
    vaddpd  %ymm4, %ymm6, %ymm6      # ymm6 = A + u1*v1
    vaddpd  %ymm5, %ymm6, %ymm6      # ymm6 = A + u1*v1 + u2*v2

    # Store back
    vmovupd %ymm6, (%r13, %rax, 8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lstep1_vec

.Lstep1_tail_start:
    # Scalar tail for j = r15 to n-1
    # rax = r15
    cmpq    %rdi, %rax
    je      .Lstep1_next_row
.Lstep1_tail:
    # j = rax
    # A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    # u1[i] in xmm0, u2[i] in xmm1 (but we broadcast them, so they're in ymm0/ymm1)
    # Load v1[j], v2[j]
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%rcx, %r12), %xmm2
    movsd   (%r9, %r12), %xmm3
    movsd   (%r13, %r12), %xmm4

    # xmm4 = A + u1*v1 + u2*v2
    # u1[i] is in the low qword of ymm0, u2[i] in ymm1
    # Let's extract them
    # Actually, let's just use the scalar versions
    # u1[i] = rdx + i*8, but we already loaded it. Let me reload for scalar.
    # Better: keep u1[i] and u2[i] in scalar form too.
    # Let me reload:
    movq    %r14, %r12
    shlq    $3, %r12
    movsd   (%rdx, %r12), %xmm5      # xmm5 = u1[i]
    movsd   (%r8, %r12), %xmm6       # xmm6 = u2[i]

    # v1[j] in xmm2, v2[j] in xmm3, A in xmm4
    vmulpd  %xmm5, %xmm2, %xmm7      # xmm7 = u1[i] * v1[j]
    vmulpd  %xmm6, %xmm3, %xmm2      # xmm2 = u2[i] * v2[j]
    vaddpd  %xmm7, %xmm4, %xmm4      # xmm4 = A + u1*v1
    vaddpd  %xmm2, %xmm4, %xmm4      # xmm4 = A + u1*v1 + u2*v2

    movsd   %xmm4, (%r13, %r12)

    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lstep1_tail

.Lstep1_next_row:
    addq    $1, %r14
    cmpq    %rdi, %r14
    jb      .Lstep1_loop

    # Step 2: x += beta * A^T y
    # for each row r (0 to n-1):
    #   t = beta * y[r]
    #   for each col c: x[c] += t * A[r][c]

    # beta is saved at [rsp+8]
    # y = rbx, x = r11, A = rsi, n = rdi

    xorq    %r14, %r14          # row r = 0
    cmpq    %r14, %rdi
    je      .Lend_step2
.Lstep2_loop:
    # r = r14
    # y[r]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rbx, %rax), %xmm0   # xmm0 = y[r]

    # t = beta * y[r]
    movsd   8(%rsp), %xmm1        # xmm1 = beta
    vmulpd  %xmm1, %xmm0, %xmm0   # xmm0 = beta * y[r]

    # Broadcast to ymm
    vmovsd  %xmm0, %ymm0          # ymm0 = t broadcast

    # A row r starts at rsi + r*n*8
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13    # r13 = A row pointer

    # For each col c, x[c] += t * A[r][c]
    # Vector: 4 at a time
    xorq    %rax, %rax            # c = 0
    cmpq    %rax, %r15
    je      .Lstep2_tail_start
.Lstep2_vec:
    # c = rax
    # A[r][c..c+3]
    vmovupd (%r13, %rax, 8), %ymm1   # ymm1 = A[r][c..c+3]
    # t * A
    vmulpd  %ymm0, %ymm1, %ymm1      # ymm1 = t * A[r][c..c+3]
    # x[c..c+3]
    vmovupd (%r11, %rax, 8), %ymm2   # ymm2 = x[c..c+3]
    vaddpd  %ymm1, %ymm2, %ymm2      # ymm2 = x + t*A
    vmovupd %ymm2, (%r11, %rax, 8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lstep2_vec

.Lstep2_tail_start:
    # Scalar tail
    cmpq    %rdi, %rax
    je      .Lstep2_next_row
.Lstep2_tail:
    # c = rax
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r13, %r12), %xmm1      # xmm1 = A[r][c]
    vmulpd  %xmm0, %xmm1, %xmm1      # xmm1 = t * A[r][c]
    movsd   (%r11, %r12), %xmm2      # xmm2 = x[c]
    vaddpd  %xmm1, %xmm2, %xmm2      # xmm2 = x + t*A
    movsd   %xmm2, (%r11, %r12)

    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lstep2_tail

.Lstep2_next_row:
    addq    $1, %r14
    cmpq    %rdi, %r14
    jb      .Lstep2_loop

    # Step 3: x += z
    # for each c: x[c] = x[c] + z[c]
    # x = r11, z = r12

    xorq    %rax, %rax            # c = 0
    cmpq    %rax, %r15
    je      .Lstep3_tail_start
.Lstep3_vec:
    # c = rax
    vmovupd (%r12, %rax, 8), %ymm0   # ymm0 = z[c..c+3]
    vmovupd (%r11, %rax, 8), %ymm1   # ymm1 = x[c..c+3]
    vaddpd  %ymm0, %ymm1, %ymm1      # ymm1 = x + z
    vmovupd %ymm1, (%r11, %rax, 8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lstep3_vec

.Lstep3_tail_start:
    cmpq    %rdi, %rax
    je      .Lend_step3
.Lstep3_tail:
    # c = rax
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r12, %r12), %xmm0     # Wait, z = r12 but we're using r12 as temp. Bug!
    # Let me fix: z is in r12, but I'm overwriting it. Need to be careful.
    # Let me use a different approach: load z pointer into a different register
    # Actually, z was loaded into r12 at the start. Let me save it.
    # This is a problem. Let me reload z from the stack.
    movq    88(%rsp), %r12          # z
    movsd   (%r12, %rax, 8), %xmm0  # Wait, rax is the index, not offset.
    # rax = c, so offset is c*8
    movq    %rax, %r14
    shlq    $3, %r14
    movsd   (%r12, %r14), %xmm0     # xmm0 = z[c]
    movsd   (%r11, %r14), %xmm1     # xmm1 = x[c]
    vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = x + z
    movsd   %xmm1, (%r11, %r14)

    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lstep3_tail

.Lend_step3:
    # Step 4: w += alpha * A x
    # for each row i (0 to n-1):
    #   d = sum_j A[i][j] * x[j]
    #   w[i] = w[i] + alpha * d

    # w = r10, x = r11, A = rsi, alpha at [rsp+0]

    xorq    %r14, %r14          # row i = 0
    cmpq    %r14, %rdi
    je      .Lend_step4
.Lstep4_loop:
    # i = r14
    # A row i starts at rsi + i*n*8
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13    # r13 = A row pointer

    # Compute dot product: d = sum_j A[i][j] * x[j]
    # Vector: 4 at a time, accumulate in 4 lanes then reduce
    # ymm0 = accumulated partial sum (4 lanes)

    # Initialize accumulator
    vzero   %ymm0               # ymm0 = 0

    xorq    %rax, %rax            # j = 0
    cmpq    %rax, %r15
    je      .Lstep4_dot_tail_start
.Lstep4_dot_vec:
    # j = rax
    # A[i][j..j+3]
    vmovupd (%r13, %rax, 8), %ymm1   # ymm1 = A[i][j..j+3]
    # x[j..j+3]
    vmovupd (%r11, %rax, 8), %ymm2   # ymm2 = x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3      # ymm3 = A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm3, %ymm0, %ymm0      # ymm0 += A[i][j..j+3] * x[j..j+3]

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lstep4_dot_vec

.Lstep4_dot_tail_start:
    # Scalar tail
    cmpq    %rdi, %rax
    je      .Lstep4_dot_reduce
.Lstep4_dot_tail:
    # j = rax
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r13, %r12), %xmm1      # xmm1 = A[i][j]
    movsd   (%r11, %r12), %xmm2      # xmm2 = x[j]
    vmulpd  %xmm1, %xmm2, %xmm3      # xmm3 = A[i][j] * x[j]
    # Add to ymm0's low lane (lane 0)
    # ymm0 has 4 lanes, we need to add to lane 0
    # Extract lane 0, add, store back
    # Actually, let's just do scalar accumulation separately
    # Hmm, this is getting complicated. Let me use a scalar accumulator for the tail.

    # Let me rethink: for the dot product, I'll use 4 separate scalar accumulators
    # for the 4 vector lanes, plus handle tail separately.
    # Actually, simpler: just do the whole dot product in scalar if it's short,
    # or mix. Let me just do vector with 4 accumulators.

    # Let me redo step 4 dot product more carefully.
    # Use 4 ymm registers? No, use 4 scalar accumulators.
    # Or: use ymm0 for the 4-lane accumulator, and for the tail,
    # extract the relevant lane, add, store back.

    # For the tail, j starts at r15 (which is 0 mod 4), so we process
    # j = r15, r15+1, ..., n-1. These are scalar.
    # The lane for j mod 4 determines which lane of ymm0 to update.

    # Let me just do it simply: for tail elements, add to the corresponding lane.
    # Lane k of ymm0 corresponds to element k of the 4-element group.
    # For j, the lane is j mod 4.

    # This is complex. Let me just do a separate scalar sum for the tail.
    # d_tail = 0
    # for j in tail: d_tail += A[i][j] * x[j]
    # Then add d_tail to the appropriate lane of ymm0? No, d_tail is a scalar,
    # but the vector sum has 4 partial sums.

    # I think the cleanest approach: do the entire dot product in scalar,
    # or do it all in vector with proper reduction.

    # Let me just do the dot product entirely in scalar for simplicity,
    # since the problem doesn't specify performance requirements.
    # Actually no, let me do it properly with vector.

    # New approach for dot product:
    # Use 4 separate scalar accumulators: acc0, acc1, acc2, acc3
    # For j = 0..n-1:
    #   lane = j mod 4
    #   acc[lane] += A[i][j] * x[j]
    # Then d = acc0 + acc1 + acc2 + acc3

    # But this is scalar. For vector, we process 4 at a time:
    # ymm0[0..3] = A[i][j..j+3] * x[j..j+3]
    # acc[0..3] += ymm0[0..3]

    # Let me use 4 xmm registers as scalar accumulators for the 4 lanes,
    # and process 4 at a time with vector multiply-add.

    # Actually, the simplest correct approach:
    # ymm0 = 0
    # for j in 0..n4-1 step 4:
    #   ymm1 = A[i][j..j+3]
    #   ymm2 = x[j..j+3]
    #   ymm1 = ymm1 * ymm2
    #   ymm0 = ymm0 + ymm1
    # For j in n4..n-1:
    #   scalar: add A[i][j]*x[j] to the appropriate lane of ymm0
    #     lane = j - n4 (0, 1, 2, or 3)
    # Reduce: d = ymm0[0] + ymm0[1] + ymm0[2] + ymm0[3]

    # For the tail, let me handle it by extracting and adding to the right lane.

    # Let me just implement it. For the tail element at index j (where j >= n4):
    # lane = j - n4  (which is 0, 1, 2, or 3)
    # We need to add A[i][j]*x[j] to lane `lane` of ymm0.

    # To do this:
    # - Load A[i][j] and x[j], multiply -> scalar product
    # - Create a ymm with this value in lane `lane` and 0 elsewhere
    # - Add to ymm0

    # Creating a ymm with value in one lane:
    # - Insert into xmm, then broadcast or just use the right method
    # - Or: extract the lane, add, insert back

    # This is getting complex. Let me just do the entire dot product in scalar.
    # n is at most... well, it's a long, so could be large. But for correctness,
    # scalar is fine. Let me just do scalar dot product.

    # Actually, let me just do the vector part for the main body and scalar for tail,
    # and for the tail, I'll just add to a separate scalar sum, then add all 4 lanes
    # of ymm0 plus the scalar sum.

    # Revised plan for dot product:
    # ymm0 = 0 (4 lanes)
    # scalar_sum = 0
    # for j in 0..n4-1 step 4:
    #   vector multiply-add into ymm0
    # for j in n4..n-1:
    #   scalar_sum += A[i][j] * x[j]
    # d = (ymm0[0] + ymm0[1] + ymm0[2] + ymm0[3]) + scalar_sum

    # This works! Let me implement this.

    # I need to restart step 4 with this approach. Let me rewrite step 4.

    # Actually, I'm getting confused with the register usage. Let me restart
    # the entire function with a cleaner approach.

    # I'll just write the whole thing cleanly now.

    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Save alpha and beta
    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # Load w, x, y, z
    # Original stack: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z
    # After push 5 (40 bytes) + subq 16 = 56 bytes offset
    movq    64(%rsp), %r10     # w
    movq    72(%rsp), %r11     # x
    movq    80(%rsp), %rbx     # y
    movq    88(%rsp), %r12     # z

    # n = rdi, A = rsi, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
    # r15 = n & -4
    movq    %rdi, %rax
    andq    $-4, %rax, %r15    # r15 = n & -4

    # Step 1: Update A
    # for i = 0..n-1:
    #   for j = 0..n-1:
    #     A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorq    %r14, %r14
.Ls1_i:
    cmpq    %rdi, %r14
    jge     .Ls1_done

    # Compute A row pointer
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    # Load u1[i], u2[i]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rdx, %rax), %xmm0   # u1[i]
    movsd   (%r8, %rax), %xmm1    # u2[i]
    vmovsd  %xmm0, %ymm0
    vmovsd  %xmm1, %ymm1

    # Vector part: j = 0..n4-1
    xorq    %rax, %rax
.Ls1_j_vec:
    cmpq    %r15, %rax
    jge     .Ls1_j_tail
    vmovupd (%rcx, %rax, 8), %ymm2
    vmovupd (%r9, %rax, 8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm4
    vmulpd  %ymm1, %ymm3, %ymm5
    vmovupd (%r13, %rax, 8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Ls1_j_vec

.Ls1_j_tail:
    cmpq    %rdi, %rax
    jge     .Ls1_i_next
.Ls1_j_tail_loop:
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%rcx, %r12), %xmm2
    movsd   (%r9, %r12), %xmm3
    movsd   (%r13, %r12), %xmm4
    # u1[i] in xmm0, u2[i] in xmm1
    vmulpd  %xmm0, %xmm2, %xmm5
    vmulpd  %xmm1, %xmm3, %xmm6
    vaddpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm6, %xmm4, %xmm4
    movsd   %xmm4, (%r13, %r12)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ls1_j_tail_loop

.Ls1_i_next:
    addq    $1, %r14
    jmp     .Ls1_i

.Ls1_done:
    # Step 2: x += beta * A^T y
    # for r = 0..n-1:
    #   t = beta * y[r]
    #   for c = 0..n-1:
    #     x[c] += t * A[r][c]

    xorq    %r14, %r14
.Ls2_r:
    cmpq    %rdi, %r14
    jge     .Ls2_done

    # t = beta * y[r]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rbx, %rax), %xmm0   # y[r]
    movsd   8(%rsp), %xmm1        # beta
    vmulpd  %xmm1, %xmm0, %xmm0   # t
    vmovsd  %xmm0, %ymm0

    # A row r
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    # c loop
    xorq    %rax, %rax
.Ls2_c_vec:
    cmpq    %r15, %rax
    jge     .Ls2_c_tail
    vmovupd (%r13, %rax, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11, %rax, 8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .Ls2_c_vec

.Ls2_c_tail:
    cmpq    %rdi, %rax
    jge     .Ls2_r_next
.Ls2_c_tail_loop:
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r13, %r12), %xmm1
    vmulpd  %xmm0, %xmm1, %xmm1
    movsd   (%r11, %r12), %xmm2
    vaddpd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, (%r11, %r12)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ls2_c_tail_loop

.Ls2_r_next:
    addq    $1, %r14
    jmp     .Ls2_r

.Ls2_done:
    # Step 3: x += z
    xorq    %rax, %rax
.Ls3_c_vec:
    cmpq    %r15, %rax
    jge     .Ls3_c_tail
    vmovupd (%r12, %rax, 8), %ymm0
    vmovupd (%r11, %rax, 8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .Ls3_c_vec

.Ls3_c_tail:
    cmpq    %rdi, %rax
    jge     .Ls3_done
.Ls3_c_tail_loop:
    movq    %rax, %r14
    shlq    $3, %r14
    movsd   (%r12, %r14), %xmm0
    movsd   (%r11, %r14), %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r11, %r14)
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ls3_c_tail_loop

.Ls3_done:
    # Step 4: w += alpha * A x
    # for i = 0..n-1:
    #   d = dot(A[i], x)
    #   w[i] += alpha * d

    xorq    %r14, %r14
.Ls4_i:
    cmpq    %rdi, %r14
    jge     .Ls4_done

    # A row i
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    # Dot product: d = sum_j A[i][j] * x[j]
    # Vector part with 4-lane accumulator
    vzero   %ymm0
    xorq    %rax, %rax
.Ls4_j_vec:
    cmpq    %r15, %rax
    jge     .Ls4_j_tail
    vmovupd (%r13, %rax, 8), %ymm1
    vmovupd (%r11, %rax, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ls4_j_vec

.Ls4_j_tail:
    # Scalar tail: accumulate into a scalar sum
    movsd   $0.0, %xmm5        # scalar_sum
.Ls4_j_tail_loop:
    cmpq    %rdi, %rax
    jge     .Ls4_reduce
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r13, %r12), %xmm1
    movsd   (%r11, %r12), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5
    addq    $1, %rax
    jmp     .Ls4_j_tail_loop

.Ls4_reduce:
    # Reduce ymm0 (4 lanes) to a scalar
    # ymm0 = [d0, d1, d2, d3]
    # Extract all 4, sum them, add scalar_sum
    # Use vextractf128 to get upper 128 bits
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [d2, d3]
    # xmm0 = [d0, d1]
    # Sum d0+d1 and d2+d3
    # d0+d1: use haddpd or just shuffle
    # Simpler: 
    # xmm1 = [d2, d3]
    # xor xmm1 with shifted version? 
    # Let me just extract each:
    # Actually, let me do:
    # sum01 = d0 + d1
    # sum23 = d2 + d3
    # total = sum01 + sum23 + scalar_sum

    # d0 is in low qword of xmm0, d1 in high qword of xmm0
    # d2 is in low qword of xmm1, d3 in high qword of xmm1
    # Move d1 to xmm2, d3 to xmm3
    # Or use haddpd:
    # haddpd xmm0, xmm0 -> [d0+d1, d0+d1]
    # haddpd xmm1, xmm1 -> [d2+d3, d2+d3]
    # Then take low qwords and add

    vmovsd  %xmm0, %xmm2       # xmm2 = [d0, d1]
    vhaddpd %xmm2, %xmm2, %xmm2  # xmm2 = [d0+d1, d0+d1]
    vmovsd  %xmm1, %xmm3       # xmm3 = [d2, d3]
    vhaddpd %xmm3, %xmm3, %xmm3  # xmm3 = [d2+d3, d2+d3]
    # Now add low qwords
    # d = (d0+d1) + (d2+d3) + scalar_sum
    vaddsd  %xmm3, %xmm2, %xmm2  # xmm2 = (d0+d1) + (d2+d3)
    vaddsd  %xmm5, %xmm2, %xmm2  # xmm2 = d (total dot product)

    # w[i] += alpha * d
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%r10, %rax), %xmm0   # w[i]
    movsd   0(%rsp), %xmm1        # alpha
    vmulpd  %xmm1, %xmm2, %xmm2   # alpha * d
    vaddsd  %xmm2, %xmm0, %xmm0   # w[i] + alpha*d
    movsd   %xmm0, (%r10, %rax)

.Ls4_i_next:
    addq    $1, %r14
    jmp     .Ls4_i

.Ls4_done:
    # Epilogue
    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemver, .-gemver
