    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // Arguments:
    // rdi = tsteps (DateTime)
    // rsi = n (long)
    // rdx = A (double*)
    // rcx = B (double*)

    // Check for tsteps <= 0 or n <= 2 (though problem says n >= 3, we handle defensively)
    test %rdi, %rdi
    jle .done
    cmp $3, %rsi
    jl .done

    // Pre-compute loop limits and pointers
    // We store arguments in registers that are preserved or not needed later.
    // We'll use r8, r9, r10, r11, rbx, rbp, r12, r13, r14, r15 as needed.
    // Note: We must preserve rbx, rbp, r12-r15 if we use them.

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbp      // rbp = tsteps
    mov %rsi, %r15      // r15 = n
    mov %rdx, %r12      // r12 = A
    mov %rcx, %r13      // r13 = B

    // n * 8 (row stride in bytes)
    lea (%rsi, %rsi, 4), %rax  // rax = n * 5
    shl $3, %rax               // rax = n * 40 (Wait, just do n * 8)
    // Simpler: 
    lea (,%rsi,8), %r14        // r14 = 8 * n (row stride)

    // Vector constant 0.2
    movabs $0x3FC999999999999A, %rax // 0.2 as double
    movq %rax, %xmm15          // xmm15 = 0.2

    // Loop over tsteps
.time_loop:
    // Bounds:
    // i goes from 1 to n-2
    // j goes from 1 to n-2
    
    // We can optimize by computing pointers incrementally.
    // Start address of element (1, 1) for matrix A and B
    // address = base + 1 * (8*n) + 1 * 8
    lea (%r12, %r14, 1), %rdi  // rdi = A + 8n
    add $8, %rdi               // rdi = A + 8n + 8 (Current A pointer)
    
    lea (%r13, %r14, 1), %rsi  // rsi = B + 8n
    add $8, %rsi               // rsi = B + 8n + 8 (Current B pointer)

    mov $1, %rax               // rax = i (row counter)

.row_loop:
    // j loop is the inner loop
    // We need to process columns 1 to n-2.
    // Let's calculate the number of elements to process: (n-2).
    
    mov %r15, %rbx             // rbx = n
    sub $2, %rbx               // rbx = n - 2 (elements per row to process)
    
    // If using AVX2, we process 4 doubles at a time.
    // We need to handle the vector part and the remainder scalar part.

    // Reset column pointers for this row
    mov %rdi, %r8              // r8 = Current A ptr
    mov %rsi, %r9              // r9 = Current B ptr

    // Calculate end pointers for the inner loop
    // end_ptr = start_ptr + (n-2) * 8
    lea (%r8, %rbx, 8), %r10   // r10 = A row end
    lea (%r9, %rbx, 8), %r11   // r11 = B row end

    // Vector loop pointer limit (up to 4 doubles before end)
    lea -32(%r10), %r10        // Adjust end pointer for vector loop (stop if < 4 left)
    
    cmp %r8, %r10
    jle .scalar_loop_AtoB

.vector_loop_AtoB:
    // Load A row: A[i][j]
    vmovupd (%r8), %ymm0        // ymm0 = A[i][j .. j+3]
    
    // Load neighbors:
    // A[i][j-1] = -8(%r8)
    // A[i][j+1] = +8(%r8)
    // A[i-1][j] = -row_stride(%r8)
    // A[i+1][j] = +row_stride(%r8)
    
    // We can use unaligned loads.
    vmovupd -8(%r8), %ymm1      // ymm1 = A[i][j-1 .. j+2] (Left shifted by 1)
    vmovupd 8(%r8), %ymm2       // ymm2 = A[i][j+1 .. j+4] (Right shifted by 1)
    
    vmovupd (%r8, %r14, 1), %ymm3   // ymm3 = A[i+1][j .. j+3] (Down)
    vmovupd (%r8, %r14, -1), %ymm4  // ymm4 = A[i-1][j .. j+3] (Up, we'll vmovupd, simpler than vpgather)
    
    // Wait, (r8, r14, -1) is invalid syntax for scale. r8 - r14.
    
    // Correct addressing for Up:
    // Use r14 -> neg of r14? Or just compute base pointers.
    // Since we can use one base pointer, let's just use r8 - r14.
    // LEA saves us doing a sub every time.
    // Up pointer = r8 - r14.
    lea (%r8, %r14, 8), %rbx // Wait, r14 is already 8*n. 8*r14 is too big.
    
    // Let's fix the addressing. r14 = 8*n.
    // Base for up = r8 - r14.
    
    // Reload ymm3 and ymm4 correctly
    vmovupd (%r8, %r14, 1), %ymm3   // Down: r8 + r14
    
    // For Up: we need r8 - r14. 
    // We can create a negated stride in rcx or reuse a register.
    // Or just calculate the address.
    // Since we are limited on registers, let's just calculate it once per vector iteration or just use load then subtract.
    
    // Actually, VMVUPD (r8, r14, -1) isn't valid. 
    // But (r8, r14, 1) is.
    
    // Let's use `vmovupd (%r8, %r14, 1), %ymm3` for Down.
    // For Up, we use `vmovupd (%r8, %r14, 1), %ymm4`? No.
    
    // Optimization: We can pre-calculate a negative stride.
    // neg %r14 in a register? We don't need r14 elsewhere.
    // Let's keep row_stride in r14. We can do `vmovupd (%r8, %rread), %ymm`.
    // Actually, we can just use `vmovupd -64(%r8, %r14, ...)`? No.
    
    // Let's just use `sub` on a temp pointer or use `r8 + r14 - 2*r14`.
    
    // Better approach: We will use RDI for up pointer? No.
    
    // Let's store -row_stride in a register, e.g., rbx (which is free here).
    // Actually, in the scalar loop we need a counter.
    
    // Let's step back.
    // r8 = &A[i][j]
    // r9 = &B[i][j]
    // Up = r8 - r14.
    
    // Let's do the math:
    // vaddpd %ymm1, %ymm0, %ymm5   // A[i][j] + Left
    // vaddpd %ymm2, %ymm5, %ymm5   // + Right
    
    // vaddpd %ymm3, %ymm5, %ymm5   // + Down
    
    // Compute Up
    // We can do this: 
    // vaddpd %ymm4, %ymm5, %ymm5
    
    // Need to load Up.
    // We can calculate the address of Up row (i-1) start.
    // Let's adjust r8 generation logic:
    
    // Instead of just r8 pointing to current, let's assume r8 points to current row start for MAX simplicity? No.
    
    // OK, we will just compute `r8 - r14` into a register or use memory operand.
    // `vmovupd -...`
    
    // Since we are restricted to valid instructions, let's use `lea`.
    // Let's use `rbx` as a temp pointer here.
    
    lea -8(%r8, %r14, 8), %rbx // This is wrong.
    
    // Let's use `rcx` as negative stride.
    neg %r14 ? No, we use r14 as stride for `r14*1` in Up, Down.
    
    // Wait, we can just use `r8` + offset.
    // Down: r8 + r14
    // Up:   r8 - r14
    
    // In AT&T:
    // vmovupd (%r8, %r14), %ymm3  (Down)
    // We need Up.
    
    // Let's load previous row pointer once per row loop.
    
    // Revised Plan in Row Loop:
    // r8 = &A[i][1]
    // r9 = &B[i][1]
    // r15 = n
    
    // Let's do the scalar part first as the main logic, then vectorize.
}

{
    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // rdi = tsteps
    // rsi = n
    // rdx = A
    // rcx = B

    test %rdi, %rdi
    jle .Ldone
    cmp $3, %rsi
    jl .Ldone

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbp          // tsteps
    mov %rsi, %r15          // n
    mov %rdx, %r12          // A
    mov %rcx, %r13          // B

    lea (,%rsi,8), %r14     // row_stride = 8*n

    // Load 0.2 into xmm15 (or ymm15)
    movabs $0x3FC999999999999A, %rax
    movq %rax, %xmm15

    // Loop over tsteps
.Ltime_loop:
    // Start pointers for row 1
    lea (%r12, %r14, 1), %rbx  // A row 1 start
    add $8, %rbx               // A[1][1]
    lea (%r13, %r14, 1), %rcx  // B row 1 start
    add $8, %rcx               // B[1][1]

    mov $1, %rbp               // i = 1 (Row counter)
                             // We reused RBP for loop counter, but we need tsteps!
                             // Save tsteps in a callee-saved register or stack.
                             
    // Correction: Keep tsteps in RDI (caller-saved but we don't call anyone).
    // Let's keep tsteps in RDI.
    // Let's use RBP for i.

.Lrow_loop:
    // j from 1 to n-2
    // Calculate number of elements: n-2
    mov %r15, %r8
    sub $2, %r8                // r8 = n - 2
    
    // Pointers for columns
    // A_ptr = rbx
    // B_ptr = rcx
    // End pointers
    lea (%rbx, %r8, 8), %r9    // A_end (scalar)
    lea (%rcx, %r8, 8), %r10   // B_end (scalar)
    
    // Vector end pointer (stop if < 4 elements left)
    // Vector loop processes 4 elements.
    // Vector limit = end - 32
    lea -32(%r9), %r9          // Vector limit for A
    

.Lcol_loop_vec:
    cmp %rbx, %r9
    jl .Lcol_loop_scalar // No more vectors
    
    // Load A[i][j]
    vmovupd (%rbx), %ymm0       // ymm0 = A[i][j..j+3]
    
    // Load Left: A[i][j-1]
    vmovupd -8(%rbx), %ymm1     // ymm1 = A[i][j-1..j+2]
    
    // Load Right: A[i][j+1]
    vmovupd 8(%rbx), %ymm2      // ymm2 = A[i][j+1..j+4]
    
    // Load Down: A[i+1][j] -> rbx + r14
    vmovupd (%rbx, %r14, 1), %ymm3  // ymm3 = A[i+1][j..j+3]
    
    // Load Up: A[i-1][j] -> rbx - r14
    // Use rbx + r14 - 2*r14? No.
    // We can use a register holding -r14. Let's use r11.
    // But r11 is caller-saved, we can use it.
    // Actually, we can do:
    // lea (%rbx, %r14, 1), %r11
    // sub $2... no.
    
    // Let's just use `rbx` minus `r14`. 
    // Addressing mode: (base + index * scale + disp)
    // `vmovupd (%rbx), %ymm` doesn't help.
    
    // We can pass `-r14` in a register. Let's use `r12` (A start) is fixed.
    // We can subtract `r14` from `r12` to get a register `r13_row`,
    // but `rbx` moves.
    
    // Simplest Way: 
    // `vaddpd (%rbx), %ymm` ?
    
    // Let's calculate `rbx - r14` into a temp register `r11` inside the loop?
    // LEA is fast.
    
    lea -8(%rbx), %r11       // r11 = &A[i][j-1]
    sub %r14, %r11           // r11 = &A[i-1][j-1]... Wait, we want Up (j..j+3).
    
    // Reset:
    // We want address of Up, aligned with current j.
    // Current j is at rbx.
    // Up address is rbx - r14.
    
    // We can compute a static offset for row `i-1` relative to row `i`.
    // Row `i-1` starts at `r12 + (i-1)*r14`.
    // Row `i` starts at `r12 + i*r14`.
    // `rbx` = `r12 + i*r14 + j*8`.
    
    // To get `r12 + (i-1)*r14 + j*8`, we just `rbx - r14`.
    
    // We register holding `-r14`? Let's use R13.
    // R13 currently holds B base pointer. We can move B base to stack? No.
    // Let's use R10 (B scalar end) and R9 (A vec end). 
    
    // Alternative: Use AVX2 `vpsubb`? No.
    
    // Let's use `r13` as B base and move `B` to a different register for the loop?
    // R13 is B base. R12 is A base. R14 is Stride.
    
    // Let's allocate a register for negative stride.
    // We have `rdi` (tsteps), `r15` (n), `r12` (A), `r13` (B), `r14` (stride).
    // `rax`, `rcx`, `rsi`, `rdx`, `r8`, `r9`, `r10`, `r11` are scratch.
    
    // Let's make `r11` = -r14. We can do this once per row or just globally.
    // Actually, we can just make `r11` = -r14.
    
    // Wait, I need to initialize `r11` before the loops.
    // LEA before row loop: `neg %r14` copy?
    
    // Let's do: `mov %r14, %r11` ; `neg %r11`.
    // Then `vmovupd (%rbx, %r11, 1), %ymm4`.
    
    // But wait! VMVUPD supports `(%base, %index, scale, disp)`.
    // `target = base + index*scale + disp`
    // `rbx + (-r14)*1`.
    
    // Let's do this:
    // 1. Keep `r14` = stride.
    // 2. Precompute `neg_stride` in a register (e.g. RDI, saving tsteps on stack? No, tsteps is RDI).
    // 3. Keep `RDI` as tsteps.
    // 4. Use `R11` as `neg_stride`.
    
    // Initialize R11 = -r14 globally before loops.
    
}


    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    // Arguments
    // rdi = tsteps
    // rsi = n
    // rdx = A
    // rcx = B

    test %rdi, %rdi
    jle .Ldone
    cmp $3, %rsi
    jl .Ldone

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // Argument Setup
    mov %rdi, %r11      // r11 = tsteps (will use r11 as tsteps save)
    mov %rsi, %r15      // r15 = n
    mov %rdx, %r12      // r12 = A
    mov %rcx, %r13      // r13 = B
    
    // Row Stride = n * 8
    lea (,%rsi,8), %r14 // r14 = 8*n
    
    // Negative Row Stride = -8*n
    lea (,%rsi,8), %rdi // temp = 8*n
    neg %rdi
    mov %rdi, %rsi      // rsi = -8*n (Now rsi is neg_stride!)
                        // Wait, we need rsi for other things?
                        // Let's reserve rsi for neg_stride.
    
    // 0.2 load
    movabs $0x3FC999999999999A, %rax
    movq %rax, %xmm15
    
    // RDI is now free.
    
.Ltime_loop:
    // Setup Row 1 pointers
    // A row 1: r12 + 8*n + 8
    lea 8(%r12, %r14, 1), %rbx // rbx = &A[1][1]
    lea 8(%r13, %r14, 1), %rcx // rcx = &B[1][1]
    
    mov $1, %rbp               // i = 1
    
.Lrow_loop:
    // j range: 1 to n-2
    mov %r15, %r8
    sub $2, %r8                // count = n - 2
    
    // Pointers for iteration
    // A: rbx, B: rcx
    // Vector loop end for A: rbx + (count-4)*8 ? No.
    // Vector loop end for A: rbx + count*8 - 32
    lea (%rbx, %r8, 8), %r9    // A_end_scalar = rbx + 8*count
    lea (%rcx, %r8, 8), %r10   // B_end_scalar = rcx + 8*count
    
    // Vector limit: A_end - 32
    lea -32(%r9), %r9          

.Lcol_vec_loop:
    cmp %rbx, %r9
    jl .Lcol_scalar_loop_A
    
    // Load A[i][j]
    vmovupd (%rbx), %ymm0
    
    // Left: A[i][j-1]
    vmovupd -8(%rbx), %ymm1
    
    // Right: A[i][j+1]
    vmovupd 8(%rbx), %ymm2
    
    // Down: A[i+1][j] -> rbx + r14
    vmovupd (%rbx, %r14), %ymm3
    
    // Up: A[i-1][j] -> rbx + rsi (where rsi = -r14)
    vmovupd (%rbx, %rsi), %ymm4
    
    // Sum
    vaddpd %ymm1, %ymm0, %ymm5  // Center + Left
    vaddpd %ymm2, %ymm5, %ymm5  // + Right
    vaddpd %ymm3, %ymm5, %ymm5  // + Down
    vaddpd %ymm4, %ymm5, %ymm5  // + Up
    
    // * 0.2
    vmulpd %ymm15, %ymm5, %ymm5
    
    // Store to B[i][j]
    vmovupd %ymm5, (%rcx)
    
    // Advance
    add $32, %rbx
    add $32, %rcx
    jmp .Lcol_vec_loop

.Lcol_scalar_loop_A:
    // Prepare for scalar loop
    // rbx points to current A (first scalar element if any)
    // rcx points to current B
    // r9 points to A_end_scalar
    
    // Wait, we set r9 to `A_end - 32`.
    // We need the real scalar end.
    // Recalculate: r9 + 32.
    
    lea 32(%r9), %r9 // Restore A_end_scalar
    
.Lcol_scalar_loop_B:
    cmp %rbx, %r9
    je .Lrow_end // Bge, but we assume exactly matching pointers.
    
    // Load elements
    movsd (%rbx), %xmm0         // Center
    movsd -8(%rbx), %xmm1       // Left
    movsd 8(%rbx), %xmm2        // Right
    movsd (%rbx, %r14), %xmm3   // Down
    movsd (%rbx, %rsi), %xmm4   // Up
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    mulsd %xmm15, %xmm0
    
    movsd %xmm0, (%rcx)
    
    add $8, %rbx
    add $8, %rcx
    jmp .Lcol_scalar_loop_B

.Lrow_end:
    // Move to next row
    // We need to skip border columns (left: 8, right: 8) to get to next row's start.
    // Current rbx is just past A[i][n-2].
    // Next row A[i+1][1] is `rbx + 8 + 8 = rbx + 16`?
    // Let's verify.
    // Row i: indices 1..n-2 processed. rbx ends at index n-1.
    // Row i+1: index 1 is at (i+1)*stride + 8.
    // Distance = (i+1)*stride + 8 - (i*stride + (n-1)*8)
    //          = stride + 8 - 8n + 8
    //          = stride - 8n + 16
    //          = 16 (since stride = 8n).
    
    add $16, %rbx
    add $16, %rcx
    
    // Increment row count
    inc %rbp
    // Compare i < n-1
    dec %r15          // r15 = n - 1
    cmp %r15, %rbp
    jl .Lrow_loop_A
    inc %r15          // restore n
    
    // Prioritize A to B step is done. Now B to A step.
    // Wait, loop structure:
    // for t = 1 to tsteps
    //   A -> B
    //   B -> A
    // We need a mode flag.
    
    // Let's use a boolean register `r8` (0 for A->B, 1 for B->A).
    // Or simpler: do A->B, then jump to B->A, then loop.
    
    // Actually, we just finished A->B.
    // Now switch to B->A.
    
    // Swap pointers
    xchg %r12, %r13
    
    // Loop B->A
    // The code is identical except pointers are swapped.
    // We can just jump back to .Ltime_loop_setup logic? 
    
    // Let's restructure.
    // We can have a `pass` counter (2 passes per tstep).
    
    // Let's use a flag `r10` (0=A->B, 1=B->A).
    
    // Or just write the loop to handle A->B, then fall through to B->A logic?
    
    // Simplest Control Flow:
    // Outer: tsteps
    //   Inner: 2 passes (A->B, B->A)
    
    // Let's modify the loop.
    
    mov $2, %r10      // Passes per tstep (2)
    
.Ltstep_loop:
    mov $2, %r10      // Reset pass counter
    
.Lpass_loop:
    // We are starting a pass (A->B or B->A)
    // Reset row pointer
    lea 8(%r12, %r14, 1), %rbx // &Src[1][1]
    lea 8(%r13, %r14, 1), %rcx // &Dst[1][1]
    
    mov $1, %rbp               // i = 1
    
    // Row bounds
    mov %r15, %r8              // n
    dec %r8                    // n-1 (limit for loop `i < n-1`)
    
.Lpass_row_loop:
    // col bounds: n-2
    mov %r15, %rdi
    sub $2, %rdi               // count = n-2
    
    lea (%rbx, %rdi, 8), %r9   // End
    lea (%rcx, %rdi, 8), %rdx  // B_End
    
    lea -32(%r9), %r8          // Vec Limit
    
.Lpass_col_vec:
    cmp %rbx, %r8
    jl .Lpass_col_scalar
    
    vmovupd (%rbx), %ymm0
    vmovupd -8(%rbx), %ymm1
    vmovupd 8(%rbx), %ymm2
    vmovupd (%rbx, %r14), %ymm3
    vmovupd (%rbx, %rsi), %ymm4
    
    vaddpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    
    vmulpd %ymm15, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)
    
    add $32, %rbx
    add $32, %rcx
    jmp .Lpass_col_vec
    
.Lpass_col_scalar:
    lea 32(%r8), %r8 // Restore End
    
.Lpass_col_mat:
    cmp %rbx, %r8
    je .Lpass_row_end
    
    movsd (%rbx), %xmm0
    movsd -8(%rbx), %xmm1
    movsd 8(%rbx), %xmm2
    movsd (%rbx, %r14), %xmm3
    movsd (%rbx, %rsi), %xmm4
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    mulsd %xmm15, %xmm0
    
    movsd %xmm0, (%rcx)
    
    add $8, %rbx
    add $8, %rcx
    jmp .Lpass_col_mat
    
.Lpass_row_end:
    add $16, %rbx
    add $16, %rcx
    
    inc %rbp
    cmp %rbp, %r15   // Wait, limit is n-1.
                     // r15 is n. cmp enforces correct jcc.
                     // e.g. if n=5, i=1 to 3.
                     // loop starts i=1. i<4 -> 1,2,3.
                     
    // We need limit n-1.
    // Let's compute a limit.
    
    // Use r8 (which is currently freed from vec limit).
    // No, we need `n-1`.
    let's use a register or condition.
    
    // let's use `cmov` or compare with `n-1`.
    
    mov %r15, %rax
    dec %rax         // n-1
    cmp %rax, %rbp
    jl .Lpass_row_loop
    
    // Pass Finished. Swap A/B and loop.
    xchg %r12, %r13
    
    decrement pass counter
    jnz .Lpass_loop
    
    dec tsteps (r11)
    jnz .Ltstep_loop

    // Note: Since we swap A/B every pass, and do 2 passes, the swap sequence is:
    // Pass 1: A->B. Swap: r12=B, r13=A.
    // Pass 2: B->A. Swap: r12=A, r13=B.
    // Side effect: Registers return to original (r12=A, r13=B).

    // Correct implementation:
    // r11 = tsteps
    // r10 = pass count (2)
    
    // We must ensure `r10` logic is correct.
    
    // Let's assemble the final code based on this logic.
    
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    test %rdi, %rdi
    jle .Ldone
    cmp $3, %rsi
    jl .Ldone

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r11      // tsteps
    mov %rsi, %r15      // n
    mov %rdx, %r12      // A
    mov %rcx, %r13      // B
    
    lea (,%rsi,8), %r14 // stride = 8*n
    
    // neg_stride = -8*n
    lea (,%rsi,8), %rax
    neg %rax
    mov %rax, %rsi      // rsi = -stride
    
    // 0.2
    movabs $0x3FC999999999999A, %rax
    movq %rax, %xmm15

    // Loop Over Tsteps
.Ltsteps:
    mov $2, %r10        // Pass counter (Init 2)

.Lpasses:
    // Setup Row 1
    lea 8(%r12, %r14), %rbx  // &Src[1][1]
    lea 8(%r13, %r14), %rcx  // &Dst[1][1]
    
    mov $1, %rbp             // i = 1

.Lrows:
    // N-2 elements
    mov %r15, %rdi
    sub $2, %rdi             // count = n-2
    
    // Vector end pointers
    lea (%rbx, %rdi, 8), %r9 // A_end
    lea -32(%r9), %r8        // A_vec_end
    
.Lcols_vec:
    cmp %rbx, %r8
    jl .Lcols_sca
    
    vmovupd (%rbx), %ymm0
    vmovupd -8(%rbx), %ymm1
    vmovupd 8(%rbx), %ymm2
    vmovupd (%rbx, %r14), %ymm3
    vmovupd (%rbx, %rsi), %ymm4
    
    vaddpd %ymm1, %ymm0, %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    
    vmulpd %ymm15, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx)
    
    add $32, %rbx
    add $32, %rcx
    jmp .Lcols_vec

.Lcols_sca:
    lea 32(%r8), %r8         // Restore v_vec_end to scalar_end

.Lcols_sca_loop:
    cmp %rbx, %r8
    je .Lrows_next
    
    movsd (%rbx), %xmm0
    movsd -8(%rbx), %xmm1
    movsd 8(%rbx), %xmm2
    movsd (%rbx, %r14), %xmm3
    movsd (%rbx, %rsi), %xmm4
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    addsd %xmm3, %xmm0
    addsd %xmm4, %xmm0
    
    mulsd %xmm15, %xmm0
    
    movsd %xmm0, (%rcx)
    
    add $8, %rbx
    add $8, %rcx
    jmp .Lcols_sca_loop

.Lrows_next:
    // Next row offset
    // current rbx is at  src[i][n-1]
    // Next row src[i+1][1] is at rbx + 16
    add $16, %rbx
    add $16, %rcx
    
    inc %rbp
    cmp %rbp, %r15   // Wait, loop limit `i < n-1`.
                     // We want `i` to go 1, 2, ..., n-2.
                     // Condition `i < n-1`.
    
    // Compute limit `n-1`.
    // tmp = r15; dec tmp; cmp %rbp, %tmp; jg .Lrows
    
    // Efficient compare:
    // cmp %rbp, %r15
    // jle ... (Since i < n-1 is implied by i < n).
    // If n=5, loop runs for i=1, 2, 3.
    // i=1 < 5.
    // i=2 < 5.
    // i=3 < 5.
    // i=4 < 5. (Break).
    // But we want up to n-2.
    
    // R15 is n.
    // We want 1 to n-2 inclusive.
    // This means loop repeats for n-2 times.
    
    // Control: 
    // i starts 1.
    // n is R15.
    // limit is n-1.
    
    mov %r15, %rax
    dec %rax         // n-1
    cmp %rax, %rbp
    jl .Lrows
    
    // Pass finishes
    xchg %r12, %r13
    dec %r10
    jnz .Lpasses
    
    // Tstep finishes
    dec %r11
    jnz .Ltsteps
    
    // Restore
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.Ldone:
    ret
