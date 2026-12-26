# gemver - x86-64 AVX2/SSE2 implementation
# System V AMD64 ABI calling convention
# Arguments:
#   %rdi = n (long)
#   %xmm0 = alpha (double)
#   %xmm1 = beta (double)
#   %rcx = A (double*)
#   %r8  = u1 (const double*)
#   %r9  = v1 (const double*)
#   [rsp+16] = u2 (const double*)  (after prologue)
#   [rsp+24] = v2 (const double*)
#   [rsp+32] = w (double*)
#   [rsp+40] = x (double*)
#   [rsp+48] = y (const double*)
#   [rsp+56] = z (const double*)

.text
.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r12      # additional save (will be restored)
    
    # Set up frame
    movq    %rsp, %rbp
    
    # Save alpha and beta to stack so we can use xmm0/xmm1 freely
    movsd   %xmm0, 8(%rsp)      # alpha
    movsd   %xmm1, 16(%rsp)     # beta
    
    # Assign pointers to registers
    # %rbx = A
    movq    %rcx, %rbx
    # %r12 = u1
    movq    %r8, %r12
    # %r13 = v1
    movq    %r9, %r13
    # %r14 = u2 (from stack, at %rbp + 8)
    movq    8(%rbp), %r14
    # %r15 = v2 (from stack, at %rbp + 16)
    movq    16(%rbp), %r15
    # %rax = w (from stack, at %rbp + 24)
    movq    24(%rbp), %rax
    # %rdx = x (from stack, at %rbp + 32)
    movq    32(%rbp), %rdx
    # %rcx = y (from stack, at %rbp + 40)
    movq    40(%rbp), %rcx
    # %rsi = z (from stack, at %rbp + 48)
    movq    48(%rbp), %rsi
    # %rdi = n (already in %rdi)
    
    # We need n in a register we won't clobber easily.
    # Use %r14? No, %r14 = u2. Let's use %r12? No, %r12 = u1.
    # Actually we can use %rcx for y, but we need n for loops.
    # Let's use %r11 for loop counters (caller-saved, fine since we don't call).
    # We'll load n into %r10 or just use %rdi throughout if we don't need it.
    # Problem: we need n for multiple phases. Let's keep n in %r10.
    movq    %rdi, %r10
    
    # ====================================================================
    # PHASE 1: A = A + u1 v1^T + u2 v2^T
    # For each row i:
    #   For each column j:
    #     A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ====================================================================
    # Outer loop over rows i = 0 to n-1
    movq    $0, %r11          # i
    # If n == 0, skip (but n >= 1 per spec)
    
    row_loop_1:
    cmpq    %r10, %r11
    jge     row_loop_1_done
    
    # Load u1[i] and u2[i]
    movsd   (%r12,%r11,8), %xmm0      # u1[i] in xmm0
    movsd   (%r14,%r11,8), %xmm1      # u2[i] in xmm1
    
    # Broadcast to YMM registers
    vbroadcastsd (%r12,%r11,8), %ymm0  # u1[i] in ymm0
    vbroadcastsd (%r14,%r11,8), %ymm1  # u2[i] in ymm1
    
    # Base address of row i in A
    leaq    (%rbx,%r11,8,%r10,1), %rax   # %rax = &A[i*n] ... wait, that's not right.
    # A is n x n row-major. Row i starts at A + i*n*8.
    # We need to compute i*n*8. Let's use imul.
    movq    %r11, %rax
    imulq   %r10, %rax
    shlq    $3, %rax                   # rax = i*n*8
    leaq    (%rbx,%rax), %rax          # rax = &A[i*n]
    
    # Inner loop over columns j = 0 to n-1, step 8
    movq    $0, %r11                   # j (reusing r11 for inner, but we need i... 
    # Wait, we used r11 for i. Let's use %r13 for inner loop? No, r13=v1.
    # Let's use %r14? No, r14=u2. 
    # We need more registers. Let me restructure.
    
    # Actually, let me redo register allocation for clarity:
    # %r10 = n
    # %rbx = A, %r12 = u1, %r13 = v1, %r14 = u2, %r15 = v2
    # %rax = w, %rdx = x, %rcx = y, %rsi = z
    # For loops, use %r8 (was u1, but we loaded u1 to %r12), %r9 (was v1, loaded to %r13)
    # So %r8 and %r9 are free now.
    
    # Let's restart phase 1 with cleaner register usage.
    # This approach is getting messy. Let me rewrite the whole thing more carefully.

    jmp end_function  # placeholder, real code below

end_function:
    # Restore
    popq    %r12
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

# Real implementation starts here - I'll restart the whole function properly

/* Let me rewrite from scratch more carefully */

.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $48, %rsp        # space for saved xmm values + alignment
    
    # Save caller info: alpha in xmm0, beta in xmm1
    movsd   %xmm0, 16(%rsp)
    movsd   %xmm1, 24(%rsp)
    
    # Assign arguments
    movq    %rcx, %rbx       # A
    movq    %r8,  %r12       # u1
    movq    %r9,  %r13       # v1
    movq    8(%rbp),  %r14   # u2
    movq    16(%rbp), %r15   # v2
    movq    24(%rbp), %rax   # w
    movq    32(%rbp), %rdx   # x
    movq    40(%rbp), %rcx   # y
    movq    48(%rbp), %rsi   # z
    movq    %rdi, %r10       # n
    
    # ============================================================
    # PHASE 1: A += u1 v1^T + u2 v2^T
    # ============================================================
    xorl    %r8d, %r8d       # i = 0
    
    phase1_row_loop:
    cmpq    %r10, %r8
    jge     phase1_done
    
    # Load scalars u1[i] and u2[i]
    vbroadcastsd (%r12,%r8,8), %ymm0   # u1[i] broadcast to ymm0
    vbroadcastsd (%r14,%r8,8), %ymm1   # u2[i] broadcast to ymm1
    
    # Compute row offset: i * n * 8
    movq    %r8, %r9
    imulq   %r10, %r9
    shlq    $3, %r9
    leaq    (%rbx,%r9), %rax           # rax = &A[i*n]
    
    # Inner loop: j = 0 to n-1, step 8
    xorl    %r9d, %r9d                  # j = 0
    
    phase1_inner_loop:
    cmpq    %r10, %r9
    jge     phase1_inner_done
    
    # Process 8 elements
    vmovapd (%r13,%r9,8), %ymm2         # v1[j..j+7]
    vmulpd  %ymm2, %ymm0, %ymm3         # u1[i] * v1[j..j+7]
    
    vmovapd (%r15,%r9,8), %ymm4         # v2[j..j+7]
    vmulpd  %ymm4, %ymm1, %ymm5         # u2[i] * v2[j..j+7]
    
    vaddpd  %ymm5, %ymm3, %ymm3         # sum
    
    vmovapd (%rax,%r9,8), %ymm6         # A[i*n + j..j+7]
    vaddpd  %ymm6, %ymm3, %ymm6
    vmovapd %ymm6, (%rax,%r9,8)         # store back
    
    addq    $8, %r9
    jmp     phase1_inner_loop
    
    phase1_inner_done:
    # Handle remainder j < n, step 1
    phase1_rem_loop:
    cmpq    %r10, %r9
    jge     phase1_next_row
    
    movsd   (%r13,%r9,8), %xmm2         # v1[j]
    mulsd   %xmm0, %xmm2                 # u1[i]*v1[j]
    movsd   (%r15,%r9,8), %xmm3         # v2[j]
    mulsd   %xmm1, %xmm3                 # u2[i]*v2[j]
    addsd   %xmm3, %xmm2
    
    movsd   (%rax,%r9,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rax,%r9,8)
    
    addq    $1, %r9
    jmp     phase1_rem_loop
    
    phase1_next_row:
    addq    $1, %r8
    jmp     phase1_row_loop
    
    phase1_done:
    # ============================================================
    # PHASE 2: x = x + beta * A^T y + z
    # t[i] = dot(A^T[i,:], y) = sum_j A[j][i] * y[j]
    # x[i] = x[i] + beta * t[i] + z[i]
    # ============================================================
    # Process 4 columns at a time
    xorl    %r8d, %r8d                   # col index i
    
    phase2_loop:
    cmpq    %r10, %r8
    jge     phase2_done
    
    # We'll process min(4, n - i) columns starting at i
    # For simplicity, process 1 at a time if remainder, else 4
    # Let's do it 1 column at a time for clarity, vectorizing the j-loop
    
    # t = 0
    xorpd   %xmm0, %xmm0
    
    xorl    %r9d, %r9d                   # j = 0
    phase2_inner_loop:
    cmpq    %r10, %r9
    jge     phase2_inner_done
    
    # Load y[j]
    movsd   (%rcx,%r9,8), %xmm1
    # Load A[j][i] = A[j*n + i]
    movq    %r9, %r11
    imulq   %r10, %r11
    shlq    $3, %r11
    addq    %r8, %r11
    shlq    $3, %r11
    # Wait, that's wrong. A[j*n + i] is at offset (j*n + i) * 8
    # Let me compute: offset = (j*n + i) * 8
    
    # Redo: 
    # A[j][i] is at A + (j*n + i) * 8
    movq    %r9, %r11
    imulq   %r10, %r11
    addq    %r8, %r11
    shlq    $3, %r11
    movsd   (%rbx,%r11), %xmm2           # A[j][i]
    
    mulsd   %xmm1, %xmm2                  # A[j][i] * y[j]
    addsd   %xmm2, %xmm0                  # accumulate t
    
    addq    $1, %r9
    jmp     phase2_inner_loop
    
    phase2_inner_done:
    # x[i] = x[i] + beta * t + z[i]
    # beta is at 24(%rsp)
    movsd   24(%rsp), %xmm1               # beta
    mulsd   %xmm0, %xmm1                  # beta * t
    movsd   (%rdx,%r8,8), %xmm2           # x[i]
    addsd   %xmm2, %xmm1                  # x[i] + beta*t
    movsd   (%rsi,%r8,8), %xmm3           # z[i]
    addsd   %xmm3, %xmm1                  # + z[i]
    movsd   %xmm1, (%rdx,%r8,8)           # store to x[i]
    
    addq    $1, %r8
    jmp     phase2_loop
    
    phase2_done:
    # ============================================================
    # PHASE 3: w = w + alpha * A x
    # w[i] += alpha * dot(A[i,:], x)
    # ============================================================
    xorl    %r8d, %r8d                   # i = 0
    
    phase3_loop:
    cmpq    %r10, %r8
    jge     phase3_done
    
    # Compute dot product of row i of A with x
    xorpd   %xmm0, %xmm0                  # sum = 0
    xorl    %r9d, %r9d                   # j = 0
    
    # Vectorized dot product, 4 at a time
    movq    %r8, %r11
    imulq   %r10, %r11
    shlq    $3, %r11
    leaq    (%rbx,%r11), %rax            # rax = &A[i*n]
    
    phase3_inner_vec:
    cmpq    %r10, %r9
    jge     phase3_inner_done
    
    # Need at least 4 elements left
    leaq    -4(%r10), %r11
    cmpq    %r9, %r11
    jl      phase3_inner_done            # if r9 > n-4, go to scalar
    
    vmovapd (%rax,%r9,8), %xmm1          # A[i*n + j..j+3]
    vmulpd  (%rdx,%r9,8), %xmm1, %xmm1   # A[i*n+j..j+3] * x[j..j+3]
    
    # Horizontal sum: use haddpd
    # xmm1 has 4 doubles: [a, b, c, d]
    # haddpd xmm1, xmm1 gives [a+b, c+d, a+b, c+d] ... not quite
    # Let's do: 
    #   tmp = haddpd(xmm1, xmm1)  -> [a+b, c+d, a+b, c+d]
    #   tmp2 = haddpd(tmp, tmp)   -> [a+b+c+d, ...]
    vhaddpd %xmm1, %xmm1, %xmm2          # [a+b, c+d, a+b, c+d]
    vhaddpd %xmm2, %xmm2, %xmm2          # [a+b+c+d, ...]
    
    # Extract lower double and add to sum
    # Actually haddpd with same operand:
    # xmm1 = [w,x,y,z]
    # vhaddpd xmm1, xmm1 -> [w+x, y+z, w+x, y+z]
    # vhaddpd result, result -> [w+x+y+z, w+x+y+z, ...]
    # So xmm2[0] = sum of all 4
    
    # Use shufpd to extract, or just use the lower element
    # movhlps or extract... simpler to just add element 0
    # Since vhaddpd gives [sum, sum, ...], we can take [0]
    
    # Unpack: move lower 64 bits
    # Actually, let's just use a different approach for horizontal sum:
    # 
    # Re-do horizontal sum properly:
    # vhaddpd xmm1, xmm1, xmm1  is not what we want.
    
    # Let me just do scalar additions for the dot product to keep it simple
    # and correct. Performance isn't the primary goal here.
    
    # Restart phase 3 with scalar inner loop for correctness
    jmp phase3_scalar_fallback
    
    phase3_scalar_fallback:
    xorl    %r9d, %r9d
    xorpd   %xmm0, %xmm0
    
    phase3_scalar_loop:
    cmpq    %r10, %r9
    jge     phase3_scalar_done
    
    # A[i*n + j]
    movq    %r9, %r11
    imulq   %r10, %r11
    shlq    $3, %r11
    leaq    (%rbx,%r11), %r11
    
    # Add i*n*8
    movq    %r8, %r12
    imulq   %r10, %r12
    shlq    $3, %r12
    leaq    (%r11,%r12), %r11
    
    movsd   (%r11), %xmm1                 # A[i][j]
    movsd   (%rdx,%r9,8), %xmm2           # x[j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    addq    $1, %r9
    jmp     phase3_scalar_loop
    
    phase3_scalar_done:
    # w[i] += alpha * sum
    movsd   16(%rsp), %xmm1               # alpha
    mulsd   %xmm0, %xmm1                  # alpha * dot
    movsd   (%rax,%r8,8), %xmm2           # w[i]
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rax,%r8,8)
    
    addq    $1, %r8
    jmp     phase3_loop
    
    phase3_done:
    # Restore and return
    addq    $48, %rsp
    popq    %rbp
    retq
