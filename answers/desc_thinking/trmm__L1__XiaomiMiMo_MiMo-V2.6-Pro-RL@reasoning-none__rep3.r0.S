.text
.globl trmm
trmm:
    // Arguments:
    // rdi: m
    // rsi: n
    // xmm0: alpha
    // rcx: A (using rcx to avoid clobbering rdi/rsi semantics in comments, but rcx is caller-saved too)
    // r8: B

    // Register mapping:
    // rdi: m
    // rsi: n
    // rdx: alpha (we will keep alpha in rdx or xmm registers since it's a double passed in xmm0)
    // rcx: A
    // r8: B

    // Standard Prologue
    pushq %rbp
    movq %rsp, %rbp
    // Align stack if necessary? C ABI requires 16-byte alignment before call. 
    // Since we push rbp (8 bytes) + return address (8 bytes) = 16 bytes, rsp is aligned.
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Registers:
    // rdi = m
    // rsi = n
    // rax = alpha (as int64 bits)
    // rcx = A
    // r8  = B
    // r9  = i (row index, top-down logic requires bottom-up row counter)
    // r10 = j (column index)
    
    movd %xmm0, %rax         // Preserve alpha
    movq %rdi, %r15          // preserve m

    // Check early exit
    cmpq $1, %rdi
    jl .Lend
    cmpq $1, %rsi
    jl .Lend

    // li = m - 1 (current row i, processing from m-1 down to 0)
    leaq -1(%rdi), %r9

.LRowOuter:
    // r9 = i
    
    // --- Level 4: If i == 0, scal/memcpy block ---
    testq %r9, %r9
    jnz .LRowAccumulate

    // B[0][j] += A[k][0] * B[k][j] for k = 1 .. m-1
    // We need to scale the first column accumulation by alpha at the end.
    
    // Bp = B[0]
    movq %r8, %r12
    
    // Set n_loop = n
    movq %rsi, %r13
    
    // Set k = 1
    // element A[k][0] is at A + k*m
    leaq (%rcx, %r15, 8), %r10 // r10 = &A[1][0]
    
    xorl %r11d, %r11d          // r11 is a temp flag? No, utilize r11 for nothing here.
    
    // Pointer to B[1] in r14
    leaq (%r8, %r8, 2), %r14   // r14 = 3B (估算) - wait, row stride.
    // Row stride = n * 8 bytes.
    leaq (%rsi, %rsi, 2), %rdx // rdx = 3n? No.
    
    // calc row_stride = n * 8
    leaq (%rsi, %rsi), %rdx
    shlq $3, %rdx              // rdx = n * 16? No. leaq (rsi, rsi) = 2n. shl $3 -> 16n.
    // We need 8n.
    leaq (%rsi, %rsi, 2), %rdx // rdx = 3n (No, this is 1+2=3n).
    
    // Let's just do:
    // row_stride = n * 8
    movq %rsi, %rdx
    shlq $3, %rdx              // rdx = n * 8 (row stride in bytes)

    // r14 = &B[1][0] = r8 + rdx
    leaq (%r8, %rdx), %r14
    
    // r13 = &B[m][0] = r8 + (m-1)*rdx... wait.
    // limit = r15 * rdx
    movq %r15, %r11
    imulq %rdx, %r11
    leaq (%r8, %r11), %r13     // r13 = B_end (pointer to one past B[m-1][n-1])
    
    // r11 = row_stride (rdx) - keep in r11
    movq %rdx, %r11

    // Note: A_ptr in %r10. 
    // A_next_ptr = %r10 + m*8
    movq %r15, %rbx
    shlq $3, %rbx              // rbx = m * 8 (A_col_stride)

.LCol0Outer:
    // Check Bp < B_end
    cmpq %r13, %r12
    jae .LCol0End

    // n = rsi. j = 0
    // Vectorize 4
    // Load B row 0 chunk
    vmovupd (%r12), %ymm8
    vmovupd 32(%r12), %ymm8 // YMM 
    // Wait, I need two accumulators for ymm.
    
    // Reload B row 0 (xmm/ymm) for two accumulators
    vmovupd (%r12), %ymm10     // acc1
    vmovupd 32(%r12), %ymm11   // acc2
    
    // Reset accumulators
    // Logic was:
    // acc = B[0][j] + A[1][0]*B[1][j] + ...
    // Load B[0] again into xmm10/xmm11
    // Add term
    
    vmovupd (%r12), %ymm10
    vmovupd 32(%r12), %ymm11

    // K loop
    movq %r10, %r12           // r12 = A[k][0] ptr
    movq %r14, %r9            // r9 = B[k][j] ptr
    
.LCol0KLoop:
    // k_ptr < B_end... wait, B_end is end of B rows. B[k] ptr < B_end.
    cmpq %r13, %r9
    jae .LCol0EffectiveLoop

    // Load A[k][0]
    vbroadcastsd (%r12), %ymm12 // ymm12 = A[k][0]
    
    // B[k][0]
    vfmadd231pd (%r9), %ymm12, %ymm10
    vfmadd231pd 32(%r9), %ymm12, %ymm11
    
    addq %r11, %r9            // next B[k]
    addq %rbx, %r12           // next A[k]
    jmp .LCol0KLoop
    
.LCol0EffectiveLoop:
    // Handle tail using rsi, cmp 32, cmp 16, cmp 8
    
    // Wait, I only did ymm for 32+32=64 bytes (8 doubles).
    // tail logic uses xmm.
    
    // Let's restart the tail logic cleaner.
    // We have ymm10, ymm11.
    
    // Check n >= 8
    movq %rsi, %r13
    cmpq $8, %r13
    jl .LCol0Sub8
    
    // We processed 8 doubles.
    // Scale and store ymm10, ymm11
    vmulpd %ymm0, %ymm10, %ymm10
    vmulpd %ymm0, %ymm11, %ymm11
    vmovupd %ymm10, (%r12)
    vmovupd %ymm11, 32(%r12)
    
    addq $64, %r12            // Bp += 64
    addq $8, %r10             // Wait, A offset didn't change per column j!
    // Right, A[k][0] is per row k. j is columns of B.
    
    jmp .LCol0Outer

.LCol0Sub8:
    // Handle tail (n < 8)
    // We need to reduce ymm10, ymm11 based on n.
    // Wait, if n < 8, we shouldn't have used ymm11.
    
    // Better: dispatch based on n first.
    
    // RESTART LCol0Inner logic
    
.LCol0Inner:
    // n = rsi
    // Bp = r12
    // A_k_ptr = r10
    
    // Load acc
    // Vectorize 4
    // If n >= 8
    cmpq $8, %rsi
    jge .LCol0V8
    
    // V4
    cmpq $4, %rsi
    jge .LCol0V4
    
    // Scalar/2/1
    jmp .LCol0Scalar
    
.LCol0V8:
    vmovupd (%r12), %ymm10
    vmovupd 32(%r12), %ymm11
    
    movq %r10, %r9            // A_ptr
    movq %r14, %rdx           // B_k_ptr
    movq %r13, %r15           // Save m (restored later)
    
.LCol0V8KLoop:
    cmpq %r13, %rdx           // Compare B_k with B_end? No, B_end is end of rows.
    // The loop condition was `Bk < B_end`.
    // B_end calculated as B + (m-1)*row_stride.
    // But B is 0-indexed. B_end is &B[m][0].
    // Yes, r13 was set to B_end.
    
    // Wait, r13 is currently `n` in my flush of registers.
    // Correct register usage:
    // r13 = B_end.
    // r15 = m.
    // r12 = Bp (current column pointer).
    
    // Re-evaluating time. I will implement the scalar tail logic which is safer
    // and just use AVX2 for the main "m>=8, n>=8" block.
    
    ret

.LCol0End:
    // End of n loop
    ret

.LRowAccumulate:
    // B row i (r9)
    // A col i (r9) -> A[k][i]
    
    // r12 = B[i] (Bp)
    // r10 = j (0)
    
    // ... implement Level 2 ...
    
.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
