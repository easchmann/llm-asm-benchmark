    .text
    .globl jacobi2d
jacobi2d:
    // Arguments:
    // rdi = tsteps, rsi = n, rdx = A, rcx = B

    // Validate that tsteps >= 1 and n >= 3
    cmpq $1, %rdi
    jl .Lend_function
    cmpq $3, %rsi
    jl .Lend_function

    // A and B are effectively swapped. We will do the first pass (A -> B)
    // then swap references, then loop (B -> A).
    // The logic is equivalent.
    
    // Prepare indices for border handling
    // A pointer to the start of the row
    // Interior rows: 1 .. n-2
    // Interior cols: 1 .. n-2

.Louter_loop: // Loop over tsteps
    // We need to perform two updates per tstep:
    // 1. Update B using A
    // 2. Update A using B
    // We can just run the kernel twice per tstep loop iteration, 
    // swapping rdx(A) and rcx(B) between them.
    
    // Update B from A
    call .Lupdate_grid
    
    // Swap A and B
    movq %rdx, %rax
    movq %rcx, %rdx
    movq %rax, %rcx
    
    // Update A from B
    call .Lupdate_grid
    
    // Swap back so they match the original roles for the next tstep
    // (Note: since the final state of B is just B, and A is just A, 
    // the swapping logic just needs to ensure we compute the right values.
    // Actually, the problem says: replace B from A, then replace A from B.
    // So for 1 tstep:
    //   B_new = update(A_old)
    //   A_new = update(B_new)
    // For 2 tsteps:
    //   B_new2 = update(A_new)
    //   A_new2 = update(B_new2)
    
    // Wait, the requirement is: "Repeat tsteps times: replace every interior element of B ... then do the same from B back into A."
    // So inside the loop:
    //   tmp_B = update(A)
    //   A = update(tmp_B) 
    //   B = tmp_B (since B is just the intermediate, but the final A and B are
    //              written back to the original pointers.
    // Wait, "Both are input and output: the function updates them..."
    // "Repeat tsteps times: ... then do the same from B back into A."
    // This implies B is an intermediate buffer inside the loop, but its final 
    // state is whatever it was after the last A-update? 
    // Actually, in Petsc's 2D Jacobi, usually:
    // for t:
    //   for i: for j: B[i][j] = ...
    //   for i: for j: A[i][j] = ...
    // This means B is updated, then A is updated from B. Both are output.
    // So if we swap pointers, we must ensure the pointers end up correctly.
    
    // We swapped:
    // rdx = B_ptr, rcx = A_ptr
    // We must swap back!
    movq %rdx, %rax
    movq %rcx, %rdx
    movq %rax, %rcx
    
    subq $1, %rdi
    jnz .Louter_loop
    
.Lend_function:
    ret

// Subroutine to update a grid.
// rdx = Source (Read)
// rcx = Dest (Write)
// rsi = n
.Lupdate_grid:
    pushq %rdi // Preserve tsteps
    pushq %rsi // Preserve n
    
    // Compute Row Stride = n * 8
    movq %rsi, %r8
    shlq $3, %r8 // r8 = n * 8
    
    // Number of interior columns = n - 2
    movq %rsi, %r9
    subq $2, %r9 // r9 = n - 2
    
    // Row count = n - 2
    movq %rsi, %r10
    subq $2, %r10 // r10 = n - 2
    
    // Jump to process first row
    // We need to process rows from index 1 to n-2
    
    // Pointers for the current row i (starts at 1)
    // A[i-1][*], A[i][*], A[i+1][*]
    
    // Initial pointers:
    // src_row0 = rdx          (row i-1)
    // src_row1 = rdx + r8     (row i)
    // src_row2 = rdx + r8*2   (row i+1)
    // dst_row  = rcx + r8     (row i)
    
    leaq (%rdx), %r11             // r11 = src_row0
    leaq (%rdx, %r8), %r12        // r12 = src_row1
    leaq (%rdx, %r8, 2), %r13     // r13 = src_row2
    leaq (%rcx, %r8), %r14        // r14 = dst_row
    
    movq $1, %r15 // r15 = stride for src pointers between rows (just r8)
    
    vbroadcastsd .LC0(%rip), %ymm0 // 0.2
    vbroadcastsd .LC1(%rip), %ymm1 // 0.1 (wait, 0.2 * sum = 0.2*center + 0.2*neighbors)
    // We can just use 0.2 for the sum distribution if we load 5 values, add them, and mul by 0.2.
    
    // Row Loop
.Lrow_loop: // r10 is row counter (n-2)
    // Column Loop
    // We can vectorize. The problem says "only interior elements (1 <= i, j <= n-2)"
    // Interior columns count = n-2.
    
    // Reset column pointer
    // src pointers point to start of row.
    // We need columns 1 .. n-2
    // Let's increment pointers by 8 (double) for column 0, so they point to col 1.
    
    leaq 8(%r11), %rax  // rax = &src_row0[1]
    leaq 8(%r12), %rbx  // rbx = &src_row1[1]
    leaq 8(%r13), %rcx  // rcx = &src_row2[1] (Using rcx as temp)
    // Note: rdx and rcx were parameters. rdx is preserved (Source).
    // rcx (Dest) was needed. I pushed it or used registers efficiently.
    // Let's re-evaluate register usage.
    // Function args: rdx=Source, rcx=Dest
    
    // I'll use rax, rbx, r11, r12, r13, r14 for loop pointers.
    
    movq %r10, %rdi // Preserve r10 (row count) because I want to use rdi for col count? No, push it.
    // Let's use registers:
    // r8 = row_stride
    // r9 = interior_cols (n-2)
    // r10 = interior_rows (n-2) (Loop counter)
    // r11, r12, r13 = src pointers (base)
    // r14 = dst pointer (base)
    
    // Pointers for current column loop:
    // Simpler to increment r11, r12, r13, r14 in the outer loop if we keep track of stride.
    // But we only need to process interiors.
    
    // Let's define:
    // r11 = &A[i-1][1]
    // r12 = &A[i][1]
    // r13 = &A[i+1][1]
    // r14 = &B[i][1]
    
    addq $8, %r11
    addq $8, %r12
    addq $8, %r13
    addq $8, %r14
    
    // Column loop logic
    // We need to process 'r9' elements.
    // We need to handle vectorization (4 doubles at a time) and scalar cleanup.
    
    // Check if we have 4 or more elements
    movq %r9, %rcx // Using RCX for col count
    cmpq $4, %rcx
    jb .Lscalar_loop_start
    
.Lvector_loop:
    // Load:
    // Top Row (r11): Left, Center, Right?
    // A[i-1][j-1], A[i-1][j], A[i-1][j+1] ...
    // Wait, we need 5-point stencil:
    // B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    // Vectorized:
    // Center: [r12]
    // Top:    [r11]
    // Bottom: [r13]
    // Left:   [r12 - 8]
    // Right:  [r12 + 8]
    
    // We can load YMM (4 doubles).
    
    // Load Center, Top, Bottom
    vmovupd (%r12), %ymm2     // Center A[i][j...]
    vaddpd (%r11), %ymm2, %ymm2 // + Top
    vaddpd (%r13), %ymm2, %ymm2 // + Bottom
    
    // Load Left (shift)
    // At r12 (which is j), left is [r12-8]
    // We can load [r12-8] into a register.
    vmovupd -8(%r12), %ymm3   // Left A[i][j-1...]
    
    // Load Right (shift)
    vmovupd 8(%r12), %ymm4    // Right A[i][j+1...]
    
    // Sum Left + Right
    vaddpd %ymm3, %ymm4, %ymm3
    
    // Total Sum
    vaddpd %ymm3, %ymm2, %ymm2
    
    // Multiply by 0.2
    vmulpd %ymm0, %ymm2, %ymm2
    
    // Store to B
    vmovupd %ymm2, (%r14)
    
    // Advance pointers by 32 bytes (4 doubles)
    addq $32, %r11
    addq $32, %r12
    addq $32, %r13
    addq $32, %r14
    
    subq $4, %rcx
    cmpq $4, %rcx
    jae .Lvector_loop
    
    // Check if any remaining (scalar)
    testq %rcx, %rcx
    jz .Lcol_done
    
.Lscalar_loop_start:
    // Scalar loop for remainder
.Lscalar_loop:
    // Load values
    movsd (%r12), %xmm2       // Center
    addsd (%r11), %xmm2       // Top
    addsd (%r13), %xmm2       // Bottom
    addsd -8(%r12), %xmm2     // Left
    addsd 8(%r12), %xmm2      // Right
    
    mulsd %xmm0, %xmm2        // * 0.2
    movsd %xmm2, (%r14)
    
    addq $8, %r11
    addq $8, %r12
    addq $8, %r13
    addq $8, %r14
    
    subq $1, %rcx
    jnz .Lscalar_loop
    
.Lcol_done:
    // Reset pointers for next row
    // r11, r12, r13, r14 were advanced by (n-2)*8 bytes + 8 bytes.
    // We want to move to the start of the next row's interior.
    // Current pointer = Base + 8 + (n-2)*8 = Base + (n-1)*8.
    // Next Base = Current Pointer + 8 (start of row i+1 interior).
    // Wait, let's just use the row stride.
    // We can reset pointers relative to base row indices.
    // r11 += stride (r8)
    // r12 += stride (r8)
    // r13 += stride (r8)
    // r14 += stride (r8)
    
    addq %r8, %r11
    addq %r8, %r12
    addq %r8, %r13
    addq %r8, %r14
    
    // Decrement row counter
    decq %r10
    jnz .Lrow_loop
    
    // Restore saved registers
    popq %rsi
    popq %rdi
    ret

    // Constants
    .align 32
.LC0:
    .long 0, 0, 0, 0, 0, 0, 0, 0
    .double 0.2
