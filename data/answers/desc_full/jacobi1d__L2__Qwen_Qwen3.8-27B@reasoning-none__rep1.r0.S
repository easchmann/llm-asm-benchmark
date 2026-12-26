    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # System V calling convention:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    #
    # We need to run tsteps steps. Each step:
    #   Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    #   Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    #
    # We'll use a loop over tsteps.
    # For each step, we iterate over the interior points.
    # We can vectorize using SSE2/AVX.
    
    # Save callee-saved registers we'll use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    mov    %rdi, %r12      # r12 = tsteps
    mov    %rsi, %r13      # r13 = n
    mov    %rdx, %r14      # r14 = A
    mov    %rcx, %r15      # r15 = B
    
    # n is at least 3, so n-2 is at least 1.
    # Number of interior points = n - 2
    lea    (%r13, -2), %rax  # rax = n - 2 (number of interior points)
    
    # Outer loop over tsteps
.Louter_loop:
    # Phase 1: compute B[i] from A for i = 1..n-2
    # We need B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    #
    # We'll process 8 doubles at a time with AVX (256-bit = 8 doubles).
    # Actually, let's use 4 doubles at a time with SSE2 for simplicity, or 8 with AVX.
    # Let's use AVX to process 8 at a time.
    
    # For vectorization with AVX (8 doubles per register):
    # We need A[i-1], A[i], A[i+1] for i = k..k+7
    # So we need A[k-1..k+8], which is 10 doubles.
    # We can load:
    #   v0 = A[k-1..k+6]  (8 elements starting at index k-1)
    #   v1 = A[k..k+7]    (8 elements starting at index k)
    #   v2 = A[k+1..k+8]  (8 elements starting at index k+1)
    # Then B[k..k+7] = (v0 + v1 + v2) / 3
    # But we need to be careful: v0 has A[k-1..k+6], v1 has A[k..k+7], v2 has A[k+1..k+8].
    # The sum v0+v1+v2 gives for position j (0-indexed in the 8-element vector):
    #   pos 0: A[k-1] + A[k] + A[k+1]  -> B[k]
    #   pos 1: A[k] + A[k+1] + A[k+2]  -> B[k+1]
    #   ...
    #   pos 6: A[k+5] + A[k+6] + A[k+7] -> B[k+7]
    #   pos 7: A[k+6] + A[k+7] + A[k+8] -> B[k+8]
    # But we only want B[k..k+7], so pos 7 gives B[k+8] which is wrong if we're at the end.
    # Actually for interior computation, when we process k..k+7, we need i from k to k+7.
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # For i=k: needs A[k-1], A[k], A[k+1]
    # For i=k+7: needs A[k+6], A[k+7], A[k+8]
    # So we need A from index k-1 to k+8, which is 10 elements.
    # With 8-element vectors:
    #   Load v0 from A + 8*(k-1): gives A[k-1..k+6]
    #   Load v1 from A + 8*k: gives A[k..k+7]
    #   Load v2 from A + 8*(k+1): gives A[k+1..k+8]
    # Sum: v0+v1+v2 at position p gives A[k-1+p] + A[k+p] + A[k+1+p] = A[k+p-1]+A[k+p]+A[k+p+1]
    # For p=0: A[k-1]+A[k]+A[k+1] = 3*B[k]  ✓
    # For p=1: A[k]+A[k+1]+A[k+2] = 3*B[k+1]  ✓
    # ...
    # For p=6: A[k+5]+A[k+6]+A[k+7] = 3*B[k+7]  ✓
    # For p=7: A[k+6]+A[k+7]+A[k+8] = 3*B[k+8]  ✗ (we don't want this if k+8 >= n-1)
    #
    # So we can only process 7 elements safely per iteration? No, we need to handle the last one carefully.
    # Actually, let's just process elements one at a time or in smaller chunks to avoid boundary issues.
    # 
    # Simpler approach: process 4 at a time with SSE2, being careful about boundaries.
    # Or even simpler: just loop scalar. Given the constraints, let's do a reasonable vectorized approach.
    #
    # Let's use SSE2 with 4 doubles per iteration.
    # For i = k..k+3, we need A[k-1..k+4] (6 elements).
    # Load:
    #   x0 = A[k-1..k+2] (4 elements)
    #   x1 = A[k..k+3]   (4 elements)
    #   x2 = A[k+1..k+4] (4 elements)
    # Sum at position p: A[k-1+p]+A[k+p]+A[k+1+p] = A[k+p-1]+A[k+p]+A[k+p+1]
    # p=0: A[k-1]+A[k]+A[k+1] = 3*B[k]
    # p=1: A[k]+A[k+1]+A[k+2] = 3*B[k+1]
    # p=2: A[k+1]+A[k+2]+A[k+3] = 3*B[k+2]
    # p=3: A[k+2]+A[k+3]+A[k+4] = 3*B[k+3]
    # All valid if k+4 <= n-1, i.e., k+3 <= n-2.
    
    # Let's use a scalar loop for correctness and simplicity, since the problem doesn't specify performance requirements.
    # Actually, let's do a simple scalar loop. It's clean and correct.
    
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2
    mov    %r13, %rbx        # rbx = n
    lea    1(%rbx), %rax     # will be used for loop bounds
    # Interior: i from 1 to n-2
    # Loop counter
    mov    $1, %rcx          # rcx = i (current index)
    # End is n-1 (exclusive), so i < n-1
    lea    -1(%rbx), %r8     # r8 = n-1
    # Actually, i goes from 1 to n-2 inclusive, so i < n-1
    cmp    %rcx, %r8
    jge    .Lphase1_done
.Lphase1_loop:
    # Load A[i-1], A[i], A[i+1]
    mov    %r14, %rdx        # rdx = A
    lea    8*(%rcx), %rsi    # rsi = 8*i (offset in bytes)
    # A[i-1] is at A + 8*(i-1) = A + 8*i - 8
    # A[i] is at A + 8*i
    # A[i+1] is at A + 8*i + 8
    movsd  0*8(%rdx, %rsi, 1, -8), %xmm0   # A[i-1]
    movsd  0*8(%rdx, %rsi, 1), %xmm1       # A[i]
    movsd  0*8(%rdx, %rsi, 1, 8), %xmm2    # A[i+1]
    
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    # Divide by 3: multiply by 1/3
    # Use a constant for 1/3
    movsd  .Lone_third(%rip), %xmm3
    mulsd  %xmm3, %xmm0
    
    # Store to B[i]
    mov    %r15, %rdx        # rdx = B
    movsd  %xmm0, 0*8(%rdx, %rsi, 1)
    
    inc    %rcx
    cmp    %r8, %rcx
    jl     .Lphase1_loop
.Lphase1_done:
    
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i = 1..n-2
    mov    $1, %rcx          # rcx = i
    cmp    %rcx, %r8
    jge    .Lphase2_done
.Lphase2_loop:
    mov    %r15, %rdx        # rdx = B
    lea    8*(%rcx), %rsi    # rsi = 8*i
    movsd  0*8(%rdx, %rsi, 1, -8), %xmm0   # B[i-1]
    movsd  0*8(%rdx, %rsi, 1), %xmm1       # B[i]
    movsd  0*8(%rdx, %rsi, 1, 8), %xmm2    # B[i+1]
    
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    mulsd  .Lone_third(%rip), %xmm0
    
    mov    %r14, %rdx        # rdx = A
    movsd  %xmm0, 0*8(%rdx, %rsi, 1)
    
    inc    %rcx
    cmp    %r8, %rcx
    jl     .Lphase2_loop
.Lphase2_done:
    
    # Decrement tsteps
    dec    %r12
    jne    .Louter_loop
    
    # Restore registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.Lone_third:
    .long 0x3FC5555555555555  # 1/3 in double precision

    .size jacobi1d, .-jacobi1d
