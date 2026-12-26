.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We use a double loop: for each tstep, do two "sweeps"
    # Sweep 1: A -> B (interior of B = avg of A)
    # Sweep 2: B -> A (interior of A = avg of B)
    #
    # After all sweeps, A and B contain the updated values.
    # The boundary elements (index 0 and n-1) are never modified.

    # Set up loop counter: we do 2*tsteps sweeps total
    # But it's cleaner to do tsteps outer iterations with 2 sweeps each
    # Let's use: r12 = tsteps (outer loop), and inside do two sweeps
    
    mov r12, rdi          # r12 = tsteps
    mov r13, rsi          # r13 = n
    lea r14, [rsi - 1]    # r14 = n - 1 (last interior index)

    # Preload 3.0 into ymm for broadcasting
    movsd xmm0, .Lconst_3.0
    movddup ymm0, xmm0    # ymm0 = 3.0 in all four lanes

    # Outer loop: tsteps times
.Louter:
    test r12, r12
    jle .Ldone
    
    dec r12
    
    # === Sweep 1: read from A (rdx), write to B (rcx) ===
    # Compute interior elements i = 1 to n-2
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    
    # Vector part: handle groups of 4
    # For i from 1 to n-2 step 4 (while at least 4 elements remain)
    # We need src[i-1], src[i], src[i+1], etc.
    # For indices i, i+1, i+2, i+3:
    #   We need src[i-1] through src[i+3], that's 5 elements starting at i-1
    #   But actually we need separate loads for each term
    
    # Let's use:
    # rax = current index i (start at 1)
    # r8 = end of vector region: largest i such that i+3 <= n-2, i.e., i <= n-5
    #      so vector runs while i < n-4, i.e., i + 4 <= n-1, i.e., i < r14
    #      Actually: we need i, i+1, i+2, i+3 all <= n-2, so i+3 <= n-2 => i <= n-5
    #      So vector loop: i from 1 while i <= n-5, step 4
    #      End condition: i < n-4 (since i starts at 1, next would be i+4, need i+4 > n-5 => i > n-9... let me think differently)
    #      Number of interior elements: n-2. Vector handles 4 at a time.
    #      Vector handles indices 1 through min(n-2, 1 + 4*floor((n-2-1)/4))
    #      Let's compute: vec_end = 1 + ((n-2 - 1) & ~3) if (n-2) >= 1
    #      More simply: the last vector index start is the largest multiple-of-4-aligned-with-1... 
    #      Let's just: vec_end = 1 + ((n - 2 - 1) & -4) ... hmm
    #      Actually: interior indices are 1 to n-2, count = n-2.
    #      Vector processes indices i where i ≡ 1 (mod 4)? No, any alignment works.
    #      Let's say vector processes i = 1, 2, 3, 4, then 5, 6, 7, 8, etc.
    #      The vector loop runs while i + 3 <= n-2, i.e., i <= n-5.
    #      So vec_loop_end: i < n-4 (since i is checked before increment)
    
    mov rax, 1                # start index
    lea r8, [r13 - 4]         # r8 = n - 4; vector loop while rax < r8 (i.e., i <= n-5)
    
    # Check if we have at least 4 interior elements
    cmp r13, 5                # n >= 5 means n-2 >= 3, but we need n-2 >= 4 for any vector
    jb .Lsweep1_scalar_only
    # We need n-2 >= 4 for at least one vector iteration, i.e., n >= 6
    cmp r13, 6
    jb .Lsweep1_scalar_only
    
.Lsweep1_vec:
    # At this point: rdx = src (A), rcx = dst (B), rax = i
    # Load three sets: src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    # Using unaligned loads
    
    lea r9, [rdx + rax*8 - 8]   # &src[i-1]
    movupd ymm1, (r9)           # src[i-1], src[i], src[i+1], src[i+2]
    
    lea r9, [rdx + rax*8]       # &src[i]
    movupd ymm2, (r9)           # src[i], src[i+1], src[i+2], src[i+3]
    
    lea r9, [rdx + rax*8 + 8]   # &src[i+1]
    movupd ymm3, (r9)           # src[i+1], src[i+2], src[i+3], src[i+4]
    
    # Add them together
    addpd ymm1, ymm2
    addpd ymm1, ymm3
    
    # Divide by 3.0
    divpd ymm1, ymm0
    
    # Store to dst[i..i+3]
    lea r9, [rcx + rax*8]
    movupd (r9), ymm1
    
    add rax, 4
    cmp rax, r8
    jb .Lsweep1_vec
    
    # Now handle remaining scalar elements
    cmp rax, r14
    jb .Lsweep1_scalar
    jmp .Lsweep2_start

.Lsweep1_scalar_only:
    mov rax, 1
    
.Lsweep1_scalar:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    lea r9, [rdx + rax*8 - 8]
    movsd xmm1, (r9)            # src[i-1]
    lea r9, [rdx + rax*8]
    movsd xmm2, (r9)            # src[i]
    addsd xmm1, xmm2
    lea r9, [rdx + rax*8 + 8]
    movsd xmm2, (r9)            # src[i+1]
    addsd xmm1, xmm2
    mulsd xmm1, .Lconst_inv_3   # divide by 3 (or use divsd with 3.0)
    # Actually let's use divsd to be safe, or precompute 1/3
    # Let me use divsd with a constant
    divsd xmm1, .Lconst_3.0
    
    lea r9, [rcx + rax*8]
    movsd (r9), xmm1
    
    inc rax
    cmp rax, r14
    jb .Lsweep1_scalar
    
.Lsweep2_start:
    # === Sweep 2: read from B (rcx), write to A (rdx) ===
    # Now src = B (rcx), dst = A (rdx)
    # Same computation
    
    mov rax, 1
    lea r8, [r13 - 4]
    
    cmp r13, 6
    jb .Lsweep2_scalar_only
    
.Lsweep2_vec:
    lea r9, [rcx + rax*8 - 8]
    movupd ymm1, (r9)
    lea r9, [rcx + rax*8]
    movupd ymm2, (r9)
    lea r9, [rcx + rax*8 + 8]
    movupd ymm3, (r9)
    
    addpd ymm1, ymm2
    addpd ymm1, ymm3
    divpd ymm1, ymm0
    
    lea r9, [rdx + rax*8]
    movupd (r9), ymm1
    
    add rax, 4
    cmp rax, r8
    jb .Lsweep2_vec
    
    cmp rax, r14
    jb .Lsweep2_scalar
    jmp .Lnext_outer

.Lsweep2_scalar_only:
    mov rax, 1
    
.Lsweep2_scalar:
    lea r9, [rcx + rax*8 - 8]
    movsd xmm1, (r9)
    lea r9, [rcx + rax*8]
    movsd xmm2, (r9)
    addsd xmm1, xmm2
    lea r9, [rcx + rax*8 + 8]
    movsd xmm2, (r9)
    addsd xmm1, xmm2
    divsd xmm1, .Lconst_3.0
    
    lea r9, [rdx + rax*8]
    movsd (r9), xmm1
    
    inc rax
    cmp rax, r14
    jb .Lsweep2_scalar
    
.Lnext_outer:
    # After two sweeps, A and B have been swapped in role.
    # But wait - we need to think about this more carefully.
    # 
    # Initially: A = original, B = original
    # After sweep 1: B's interior = avg of A's original
    # After sweep 2: A's interior = avg of B's (new) values
    # Now A has been updated, B has been updated.
    # For the next tstep, we need to do the same: 
    #   sweep 1: B's interior = avg of A
    #   sweep 2: A's interior = avg of B
    # So the roles don't swap! A is always the "source" for sweep 1, B is the "destination".
    # Wait, re-reading the problem:
    # "replace every interior element of B by the average of the corresponding element of A and its two neighbours, 
    #  then replace every interior element of A by the average of the corresponding element of B and its two neighbours"
    # So in each tstep:
    #   Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for interior i
    #   Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for interior i
    # The source and destination are fixed: A->B then B->A.
    # So rdx always points to A, rcx always points to B. No swapping needed!
    
    jmp .Louter

.Ldone:
    vzeroupper
    ret

.section .rodata
.Lconst_3.0:
    .double 3.0
.Lconst_inv_3:
    .double 0.333333333333333314829616256247
.size jacobi1d, .-jacobi1d
