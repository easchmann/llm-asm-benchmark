    .text
    .globl syrk
    .type syrk, @function

syrk:
    // Arguments: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
    // We will use:
    // %rdi : n (loop counter i)
    // %rsi : m (column counter k)
    // %rdx : C pointer (destination, row i)
    // %rcx : A pointer (source row i)
    // %r8  : A pointer (source row j)
    // %r9  : C pointer (destination, row j)

    pushq   %rbx
    pushq   %r8
    pushq   %r9
    pushq   %r12
    pushq   %r13

    // Broadcast alpha and beta to vectors
    vbroadcastsd %xmm0, %ymm14      // alpha
    vbroadcastsd %xmm1, %ymm15      // beta

    movq    %rdi, %r12              // r12 = n (constant)
    xorq    %rbx, %rbx              // i = 0

.L_row_loop:
    cmpq    %r12, %rbx
    jge     .L_done

    // Update pointers for current i
    movq    %rbx, %rax
    imulq   %r12, %rax              // i * n
    leaq    (%rdx, %rax, 8), %r9    // r9 = &C[i][0]
    
    movq    %rbx, %rax
    imulq   %rsi, %rax              // i * m
    leaq    (%rcx, %rax, 8), %r13   // r13 = &A[i][0]

    xorq    %r10, %r10              // j = 0

.L_col_loop:
    // Process 4 columns at a time (j, j+1, j+2, j+3)
    movq    %rbx, %r11
    subq    %r10, %r11              // r11 = i - j
    cmpq    $3, %r11
    jl      .L_col_remainder        // if less than 3 columns left, handle scalar/remainder

    // Inner product j
    xorq    %rsi, %rsi
    vxorpd  %ymm0, %ymm0, %ymm0
.L_inner_loop_j:
    cmpq    %rsi, %rsi              // dummy cmp to support labels
    cmpq    %rsi, %rcx              // dummy
    // Using rsi as k loop counter
    // We need to loop m times.
    // Let's simplify: Use XMM for accumulation if m is small or unroll.
    // However, let's calculate the 4 inner products.

    // Reset k counter
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0     // Acc 0
    vxorpd  %ymm1, %ymm1, %ymm1     // Acc 1
    vxorpd  %ymm2, %ymm2, %ymm2     // Acc 2
    vxorpd  %ymm3, %ymm3, %ymm3     // Acc 3

    // Load A[i][k] vector
    // We can do 4 columns simultaneously if we load A[i], A[j], A[j+1]...
    // But simpler to just unroll scalar loop for m or vectorize dot product.
    // Let's vectorize the dot product over k for 32 bytes at a time.
    // But we need 4 separate accumulators.
    
.L_k_loop:
    cmpq    %rax, %rsi              // compare k with m? No, %rsi is m. 
    // Wait, first arg was n, second m.
    // Register map: n=%rdi, m=%rsi.
    // I used %rbx for i. %r10 for j.
    // And I need m.
    
    // Let's restart the loop logic clearly.
    jmp .L_skip_note
    
.L_skip_note:
    // Registers: n=%r12, m=%rsi
    // i=%rbx, j=%r10
    // C_i = %r9, A_i = %r13
    // m = %rsi
    
    // Prepare inner loop.
    xorq    %rax, %rax              // k = 0
    vxorpd  %ymm0, %ymm0, %ymm0     // Dot 0
    vxorpd  %ymm1, %ymm1, %ymm1     // Dot 1
    vxorpd  %ymm2, %ymm2, %ymm2     // Dot 2
    vxorpd  %ymm3, %ymm3, %ymm3     // Dot 3
    
    // Pointers for row j
    movq    %r10, %rdi              // idx = j
    imulq   %r12, %rdi              // j * n
    leaq    (%rcx, %rdi, 8), %r8    // A_j = &A[j][0]
    leaq    (%rdx, %rdi, 8), %r11   // C_j = &C[j][0] (Actually C[j][0])
    // Note: C is n x n, so row stride is n. A is n x m, row stride is m.
    
    // Wait, row j of A is &A[j * m]
    movq    %r10, %rdi
    imulq   %rsi, %rdi
    leaq    (%rcx, %rdi, 8), %r8    // A_j = &A[j][0]
    
    // Row j of C is &C[j * n]
    movq    %r10, %rdi
    imulq   %r12, %rdi
    leaq    (%rdx, %rdi, 8), %r11   // C_j = &C[j][0]
    
    // Vector loop for m
    movq    %rsi, %r15              // copy m
    shrq    $2, %r15                // m / 4
    jz      .L_k_remainder

.L_k_vec_loop:
    vmovupd (%r13, %rax, 8), %ymm4      // A[i][k..k+3]
    
    vmovupd (%r8, %rax, 8), %ymm5       // A[j][k..k+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    addq    $4, %r10                // Offset for next row j? No, use rdi or separate ptr.
    // R8 is A_j. We need A[j+1]. We can't easily add stride inside loop.
    // Easier: Process Dot 0 fully, then Dot 1, etc.
    // But this loses the benefit of sharing the load of A[i].
    
    // Let's try to keep registers.
    // Pointer A[i] in %r13.
    // Pointer A[j] in %r8.
    // Pointer A[j+1] in %rax? No, rax is loop counter.
    
    // Let's just accumulate 4 dots in one loop using 4 base pointers.
    
    jmp .L_cleanup_try

.L_cleanup_try:
    // Okay, let's just write the whole thing fresh and correct in the final block.
    nop

    // Jump to final code
    jmp .L_final_impl

.L_final_impl:
    // -------------------------------
    // FINAL IMPLEMENTATION STARTS HERE
    // -------------------------------
    
    // Stack save
    // (Already pushed persistent regs at start, but let's assume clean state)
    
    // Regs:
    // n -> %r12
    // m -> %rsi
    // C  -> %rdx (base)
    // A  -> %rcx (base)
    // alpha, beta -> %ymm14, %ymm15 (broadcasted)
    
    // Loop i (rows of C)
    xorq    %rbx, %rbx              // i = 0
.L_i_loop:
    cmpq    %r12, %rbx
    jge     .L_exit

    // Calc A row i: &A[i*m]
    movq    %rbx, %r8
    imulq   %rsi, %r8
    leaq    (%rcx, %r8, 8), %r13    // r13 = &A[i][0]
    
    // Calc C row i: &C[i*n]
    // Actually we just need &C[i][0] to start writing (with offsets)
    movq    %rbx, %r8
    imulq   %r12, %r8
    leaq    (%rdx, %r8, 8), %r14    // r14 = &C[i][0]

    xorq    %r10, %r10              // j = 0
    
.L_j_loop:
    cmpq    %r10, %rbx
    jl      .L_i_next               // if j > i (should be j <= i, so jl means next row if j > i)
                                    // Wait, j goes 0 to i. So j <= i.
                                    // loop while j <= i.
                                    // condition: j > i -> exit row.
                                    // so j > i (g) -> next.
    // Logic: if (j > i) break. (jl is signed Less)
    // Wait: j <= i is continue. j > i is break.
    // if (j > i) goto next row -> jg .L_i_next
    
    jg      .L_i_next
    
    // Ensure j <= i
    // Loop body starts here
    
    // Check vectorization (j + 3 <= i) i.e. i - j >= 3
    movq    %rbx, %rax
    subq    %r10, %rax
    cmpq    $3, %rax
    jl      .L_scalar_loop          // handle 2, 1, or 0 remaining roughly
                                    // Actually handle remainder robustly below.
    cols_left = i - j + 1 (including current)

    // Let's just do scalar logic first to be safe and correct, then vector.
    // Actually, the prompt asks for high performance, so vectorize if possible.
    
    // Try to do 4 columns at once.
    // We need j, j+1, j+2, j+3 <= i.
    // i.e. j+3 <= i. `lea 3(%r10), %rax; cmp %rbx, %rax; jg .L_scalar_advance`
    
    leaq    3(%r10), %rax
    cmpq    %rbx, %rax
    jg      .L_single_column        // Not enough for 4
    
    // --- 4-Column Block ---
    // Compute 4 inner products.
    // Calc pointers for A[j], A[j+1], A[j+2], A[j+3]
    // &A[(j+k)*m]
    
    // We can do this without scratch memory?
    // r13 = &A[i]
    // We need &A[j].
    movq    %r10, %r15
    imulq   %rsi, %r15
    leaq    (%rcx, %r15, 8), %r8    // r8 = &A[j] 
    
    // inner loop over m
    vxorpd  %ymm0, %ymm0, %ymm0     // dot j
    vxorpd  %ymm1, %ymm1, %ymm1     // dot j+1
    vxorpd  %ymm2, %ymm2, %ymm2     // dot j+2
    vxorpd  %ymm3, %ymm3, %ymm3     // dot j+3
    
    // We iterate m in chunks of 4.
    xorq    %r9, %r9                // k = 0
    movq    %rsi, %r11              // m
    shrq    $2, %r11                // m/4
    jz      .L_rem_4
    
.L_k_vec_4:
    vmovupd (%r13, %r9, 8), %ymm4   // A[i][k..]
    
    vmovupd (%r8, %r9, 8), %ymm5    // A[j][k..]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    addq    %rsi, %r8               // Advance pointer to A[j+1]?
                                    // No, r8 needs to step through m inside the loop!
                                    // I messed up pointers.
                                    // Row j is contiguous m doubles.
                                    // I need to access A[j][k], A[j+1][k]...
                                    // Stride between rows is m * 8 bytes.
                                    
    // Correct approach for 4 rows:
    // ptr0 = &A[j]
    // ptr1 = ptr0 + m*8
    // ptr2 = ptr1 + m*8
    // ptr3 = ptr2 + m*8
    
    // Let's set this up properly.
    jmp .L_fix_ptrs

.L_fix_ptrs:
    // Reset r8 to &A[j]
    movq    %r10, %r15
    imulq   %rsi, %r15
    leaq    (%rcx, %r15, 8), %r8    // r8 = &A[j][0]
    
    movq    %rsi, %r15
    shlq    $3, %r15                // r15 = m * 8 (row stride A)
    
    leaq    (%r8, %r15), %r9        // r9 = &A[j+1][0] (used as scratch)
    // We need 3 pointers more. We can store them in stack?
    // Or just reuse registers.
    
    // Let's calculate dots one by one in vectorized blocks?
    // No, let's use the stack to save pointers if needed.
    // Or better: calculate dot(j) fully, then j+1, etc.
    // "Only lower triangle ... are updated". This is standard SYRK.
    
    // Strategy: Loop k completely for 4 rows simultaneously.
    // Need 4 pointers.
    // Registers available: rbx(i), rsi(m), rdx(C), rcx(A), r8, r9, r10, r11, r12, r13, r14, r15
    // Used: rbx(i), rsi(m), rdx(C), rcx(A), r12(n), r13(&A[i]), r14(&C[i]), r10(j)
    // Free: r8, r9, r11, r15
    
    // r8 = &A[j]
    // r9 = &A[j+1]
    // r11 = &A[j+2]
    // r15 = &A[j+3]
    
    movq    %r10, %r8
    imulq   %rsi, %r8
    leaq    (%rcx, %r8, 8), %r8     // &A[j]
    
    movq    %rsi, %r11
    shlq    $3, %r11                // stride
    
    leaq    (%r8, %r11), %r9        // &A[j+1]
    leaq    (%r9, %r11), %rax       // &A[j+2] (using rax as temp)
    leaq    (%rax, %r11), %rdi      // &A[j+3] (using rdi as temp)
    
    // We have 4 pointers in r8, r9, rax, rdi.
    // We'll push them to preserve across loop? Or just recalculate?
    // Recalc is cheap but messy.
    
    // Let's just do 4 distinct dot products sequentially?
    // That defeats vectorization of the dot product across rows.
    // But it simplifies code.
    
    // Alternative: 
    // for k: acc += A[i][k] * A[j][k]
    // This can be vectorized over k.
    // Doing 4 columns at once:
    // load 1 vector of A[i]
    // load 4 vectors of A[j], A[j+1]...
    // multiply and accumulate.
    
    // Let's use the stack to save the pointers.
    
    subq    $32, %rsp
    movq    %r8, (%rsp)             // saved ptr A[j]
    movq    %r9, 8(%rsp)            // saved ptr A[j+1]
    movq    %rax, 16(%rsp)          // saved ptr A[j+2]
    movq    %rdi, 24(%rsp)          // saved ptr A[j+3]
    
    xorq    %rax, %rax              // k = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    
    movq    %rsi, %rdi              // m
    shrq    $2, %rdi
    jz      .L_vec4_rem
    
.L_vec4_loop:
    vmovupd (%r13, %rax, 8), %ymm4      // A[i]
    
    movq    (%rsp), %r8
    vmovupd (%r8, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    
    movq    8(%rsp), %r9
    vmovupd (%r9, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    
    movq    16(%rsp), %r8
    vmovupd (%r8, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    movq    24(%rsp), %r9
    vmovupd (%r9, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    
    addq    $4, %rax
    decq    %rdi
    jnz     .L_vec4_loop

.L_vec4_rem:
    // Horizontal sum of ymm accumulators
    // Since tail is small, simpler to accumulate scalar tail into XMM or just reduce YMM now.
    
    // Reduce ymm0 -> xmm0, etc.
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    // xmm0 = dot 0 (approx, we lost precision on tail?)
    
    // Actually, better to handle tail first.
    
    // Tail process k = m & ~3 to m
    movq    %rsi, %rdi
    andq    $3, %rdi
    jz      .L_vec4_reduce
    
.L_vec4_tail:
    vmovsd  0(%r13, %rax, 8), %xmm4
    
    movq    (%rsp), %r8
    vmovsd  (%r8, %rax, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0    // low ymm0
    
    movq    8(%rsp), %r9
    vmovsd  (%r9, %rax, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    
    movq    16(%rsp), %r8
    vmovsd  (%r8, %rax, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    
    movq    24(%rsp), %r9
    vmovsd  (%r9, %rax, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    
    incq    %rax
    decq    %rdi
    jnz     .L_vec4_tail

.L_vec4_reduce:
    // Reduce XMM 0, 1, 2, 3 (which hold the sums)
    // Note: vaddsd added to low qword of ymm.
    // We can just use XMM reduction.
    
    // xmm0 = dot0, xmm1 = dot1, xmm2 = dot2, xmm3 = dot3 (Low quadword is sum)
    
    // Update C[i][j], C[i][j+1]...
    // C[i][j] is at [r14 + j*8]
    // We are updating lower triangle, j <= i.
    // Here j, j+1, j+2, j+3 <= i.
    
    // C[i][j] = beta*C[i][j] + alpha*dot0
    // C[i][j+1]...
    
    // Pointers to C values:
    leaq    (%r14, %r10, 8), %r8    // &C[i][j]
    
    vmovsd  0(%r8), %xmm5           // C[i][j]
    vmulsd  %xmm15, %xmm5, %xmm5    // beta * C
    vmulsd  %xmm14, %xmm0, %xmm0    // alpha * dot0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r8)
    
    vmovsd  8(%r8), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r8)
    
    vmovsd  16(%r8), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r8)
    
    vmovsd  24(%r8), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r8)
    
    addq    $32, %rsp               // Pop saved pointers
    
    // Advance j
    addq    $4, %r10
    jmp     .L_j_loop

.L_scalar_loop:
    // Handled via single columns if j+3 > i
    
.L_single_column:
    // Do j, j+1... sequentially one by one (scalar)
    
.L_scalar_col:
    // Check if j > i (done with row)
    cmpq    %rbx, %r10
    jg      .L_i_next
    
    // Calc ptr A[j]
    movq    %r10, %r15
    imulq   %rsi, %r15
    leaq    (%rcx, %r15, 8), %r8    // A[j]
    
    // Inner product scalar/vectorized over m
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rsi, %rdi
    shrq    $2, %rdi                // m/4
    jz      .L_scalar_rem
    
.L_s_vec:
    vmovupd (%r13, %rax, 8), %ymm4
    vmovupd (%r8, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $4, %rax
    decq    %rdi
    jnz     .L_s_vec
    
.L_scalar_rem:
    // Tail
    movq    %rsi, %rdi
    andq    $3, %rdi
    jz      .L_s_reduce
    
.L_s_tail:
    vmovsd  (%r13, %rax, 8), %xmm4
    vmovsd  (%r8, %rax, 8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rax
    decq    %rdi
    jnz     .L_s_tail

.L_s_reduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    
    // Update C[i][j]
    leaq    (%r14, %r10, 8), %r8    // &C[i][j]
    vmovsd  (%r8), %xmm5
    vmulsd  %xmm15, %xmm5, %xmm5    // beta C
    vmulsd  %xmm14, %xmm0, %xmm0    // alpha dot
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    
    incq    %r10
    jmp     .L_j_loop

.L_i_next:
    incq    %rbx
    jmp     .L_i_loop

.L_exit:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %r9
    popq    %r8
    popq    %rbx
    ret

.size syrk, .-syrk
