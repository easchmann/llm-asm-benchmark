    .text
    .globl trmm
    .type trmm, @function
trmm:
    // Save callee-saved registers as per System V ABI
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load arguments
    // m -> %rdi, n -> %rsi, alpha -> %xmm0, A -> %rcx, B -> %r8
    // We move A to %r15 to free up %rcx if needed, and B to %r14
    movq %rdi, %r15         // r15 = m
    movq %rsi, %r14         // r14 = n
    movq %rcx, %r13         // r13 = A (base)
    movq %r8,  %r12         // r12 = B (base)

    // Move alpha to a preserved register
    vmovsd %xmm0, %xmm15    // xmm15 = alpha

    // Loop counter i = 0
    xorl %r11d, %r11d       // r11 = i (row index of B)

outer_loop_i:
    cmpq %r15, %r11
    jge end_outer           // if i >= m, done

    // Calculate &B[i][0] and &B[i + 1][0]
    // We access B[i][j] for the update.
    // Since we need B[i] and B[k] where k > i, we can start from the last row.
    // Actually, the formula is:
    // B[i][j] = alpha * (B[i][j] + sum_{k=i+1 to m-1} A[k][i] * B[k][j])
    
    // To make this cache efficient, it's better to iterate j outside? 
    // No, the inner sum depends on k. 
    // Let's stick to the structure:
    // for i: 
    //   col_p = &A[0][i]  -- actually A is row-major, so &A[k][i] is used.
    //   A[k][i] is at A + k*m + i.
    
    // We iterate j inside. Vectorization over j is the best bet.

    // Determine the number of columns n
    movq %r14, %rax         // rax = n

    // Calculate pointers for the row i of B
    // row_B_i = B + i * n
    movq %r11, %rdx
    imulq %r14, %rdx        // rdx = i * n
    leaq (%r12, %rdx, 8), %rbx // rbx = &B[i][0]

    // We need to iterate j from 0 to n-1
    // Let's handle the scalar part first to align or process remainder? 
    // Actually, let's just do the main vector loop and scalar tail.

    // Base pointer for A column i
    // We need A[k][i] for k = i+1 to m-1
    // Current pointer into A column i:
    // Start iteration k from m-1 down to i+1 (reverse order is better for memory access? 
    // No, A[k][i] is strided (stride m).)
    // But we sum over k. The order of sum doesn't matter much for the result (mostly).
    // Let's iterate k from m-1 down to i+1.
    
    // Let's pre-calculate address of &A[m-1][i]
    // A + (m-1)*m + i
    movq %r15, %r10
    imulq %r15, %r10        // r10 = m * m
    leaq (%r13, %r10, 8), %rdi // rdi = A + m*m (end of A)
    // At end of loop, we want A + (m-1)*m + i
    // Let's just calculate &A[k][i] inside the loop.
    
    // Initialize B[i][j] with current value? 
    // The formula is B[i][j] = alpha * (B[i][j] + Sum...)
    // We can accumulate the sum in a vector and add to B[i] at the end.
    // But we need to update B[i] in place if we stream?
    // Since B[k] where k>i is read-only during the update of B[i], we don't need separate storage for B.
    // We can just accumulate into a temporary buffer or accumulate column-wise in vectors.
    
    // Optimization:
    // We process B in chunks of 4 doubles (256-bit) or 2 doubles (128-bit).
    // We keep the accumulators in YMM registers.
    // We need to add w_k = A[k][i] * B[k][j] for k = m-1 down to i+1.
    // Load w = A[k][i] (scalar broadcast) -> multiply B[k][j] (vector).
    // Add to accumulator.

    // Outer loop over j chunks
inner_j_loop:
    movq %r14, %rcx         // rcx = n
    xorl %edx, %edx         // rdx = j index (in elements)
    
    // We will use 4 accumulators in ymm for the dot product of the row.
    
    // Calculate limit for vectorization: n - 3
    movq %rcx, %rsi
    subq $3, %rsi           // rsi = n - 3

vector_j_loop:
    cmpq %rsi, %rdx
    jg scalar_j_loop        // if j >= n-3, handle tail

    // Initialize accumulators
    // We accumulate (B[i][j..j+3] + Sum...)
    // Acc_temp = B[i][j]
    vmovupd (%rbx, %rdx, 8), %ymm0
    vxorpd %ymm1, %ymm1, %ymm1 // Clear accumulators for the sum part
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4

    // Inner loop k from m-1 down to i+1
    movq %r15, %r9          // r9 = m
    decq %r9                // r9 = m-1
    
    // Pointer to B[k][j]
    // B[k][j] = B + k*n + j
    // We need to iterate k.
    
    // Let's optimize addressing.
    // &B[k][j] for fixed j, variable k.
    // Address = B_base + k*n + j.
    // We can keep a running pointer or calculate on the fly.
    
    // Let's use a register pointing to B[k*n] base for current k.
    // Start k = m-1.
    
    // Check if the loop range is valid (k >= i+1)
    cmpl %r11d, %r9d
    jle skip_inner_k_vector // if m-1 <= i, no inner loop

    // Calculate &B[m-1][0]
    movq %r9, %r8
    imulq %r14, %r8         // r8 = (m-1) * n
    leaq (%r12, %r8, 8), %r10 // r10 = &B[m-1][0]
    
    // Calculate &A[m-1][i]
    // A + (m-1)*m + i
    movq %r9, %rdi
    imulq %r15, %rdi        // rdi = (m-1) * m
    leaq (%r13, %rdi, 8), %rdi // rdi = &A[m-1][0]
    leaq (%rdi, %r11, 8), %rdi // rdi = &A[m-1][i]

inner_k_vector:
    // Load scalar A[k][i] -> broadcast
    vbroadcastsd (%rdi), %ymm5
    
    // Load B[k][j..j+3]
    vmovupd (%r10, %rdx, 8), %ymm6
    
    // FMA: acc += w * B[k]
    vfmadd231pd %ymm6, %ymm5, %ymm1  // Accumulator 1
    
    // Next k
    decq %r9
    subq $8, %r10           // Move B ptr down by 1 row (n elements -> we don't know n yet)
    // Wait, to move B ptr from row k to k-1, we subtract n * 8 bytes.
    // n is in %r14.
    // To do subq, we need the byte offset.
    // Let's precompute row stride in bytes = n * 8.
    // r14 is n. Let's use a scratch register or just imul?
    
    // Better: keep row pointer in r10.
    // r10_new = r10 - n*8.
    // Let's calculate n*8 into rax earlier?
    // Yes, let's do that before the loop.
    
    // This code path is getting complex due to register allocation.
    // Let's restart the logic cleanly.
    
    // Registers:
    // r15: m
    // r14: n
    // r13: A base
    // r12: B base
    // r11: i
    
    // We can define row stride in bytes for B: bstride = n*8
    // And row stride for A: astride = m*8
    
    // Back to inner_k_vector body:
    // ... vfmadd ...
    
    // Adjust pointers
    // r10 = r10 - bstride
    // rdi = rdi - astride
    
    // Let's put these calculations here properly.
    // The code so far is a draft. Let's write the final code cleanly.

    // I will write the solution directly.

    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15         // r15 = m
    movq %rsi, %r14         // r14 = n
    movq %rcx, %r13         // r13 = A
    movq %r8, %r12          // r12 = B
    vmovsd %xmm0, %xmm15    // xmm15 = alpha

    // Precompute strides in bytes
    leaq (%r14, %r14, 4), %rbp   // rbp = n * 5 (not useful)
    
    movq %r14, %rbp
    leaq (%rbp, %rbp), %rbp      // rbp = n * 2 (temp)
    leaq (%rbp, %rbp, 2), %rbp   // rbp = n * 6 (temp)
    // Actually just calculate n*8
    leaq (%r14, %r14), %rbp      // 2n
    leaq (%rbp, %rbp), %rbp      // 4n
    leaq (%rbp, %rbp), %rbp      // 8n = bstride
    movq %rbp, %r14              // r14 = bstride (n*8)
    // Keep original n in a register if needed?
    // We need n for loop limits. Let's keep n in %rsi (it was originally there).
    movq %rsi, %r10              // r10 = n (kept)
    
    // A stride
    movq %r15, %rbp              // m
    leaq (%r15, %r15), %rbp      // 2m
    leaq (%rbp, %rbp), %rbp      // 4m
    leaq (%rbp, %rbp), %rbp      // 8m = astride
    movq %rbp, %r15              // r15 = astride (m*8) -- Wait, we need m for limits.
    // Let's keep m in %rdi (originally there).
    movq %rdi, %r11              // r11 = m
    // Now register map:
    // r11 = m
    // r10 = n
    // r13 = A_base
    // r12 = B_base
    // r15 = astride (m*8)
    // r14 = bstride (n*8)
    // xmm15 = alpha
    
    // We can free up rdi and rsi.

    // Loop i from 0 to m-1
    xorl %ecx, %ecx         // rcx = i
    
outer_loop:
    cmpq %r11, %rcx
    jge done                // if i >= m

    // Calculate &B[i][0]
    movq %rcx, %rdx
    imulq %r14, %rdx        // rdx = i * bstride
    leaq (%r12, %rdx), %rbx // rbx = &B[i][0]

    // Inner loop over j: vectorized
    // j goes from 0 to n-1
    xorl %eax, %eax         // rax = j
    
    // Vector limit: n - 3
    movq %r10, %rsi
    subq $3, %rsi

vec_loop:
    cmpq %rsi, %rax
    jg scalar_loop          // if j > n-4 (i.e. j >= n-3), do scalar

    // Initialize accumulator with B[i][j]
    vmovupd (%rbx, %rax, 8), %ymm0
    
    // Inner loop k from i+1 to m-1
    // Reverse: k from m-1 down to i+1
    // Registers for pointers:
    // rdi = &A[k][i]
    // r8 = &B[k][j]
    
    movq %r11, %r8          // m
    decq %r8                // k = m-1
    
    // Check if i < m-1
    cmpq %rcx, %r8
    jle vec_store           // if m-1 <= i, skip inner
    
    // Pointer to &A[m-1][i]
    // A_base + (m-1)*astride + i*8
    movq %r11, %rdx
    decq %rdx               // m-1
    imulq %r15, %rdx        // (m-1)*astride
    leaq (%r13, %rdx), %rdi // A + (m-1)*astride
    leaq (%rdi, %rcx, 8), %rdi // rdi = &A[m-1][i]
    
    // Pointer to &B[m-1][j]
    // B_base + (m-1)*bstride + j*8
    movq %r11, %rdx
    decq %rdx               // m-1
    imulq %r14, %rdx        // (m-1)*bstride
    leaq (%r12, %rdx), %r8  // B + (m-1)*bstride
    leaq (%r8, %rax, 8), %r8 // r8 = &B[m-1][j]

    // Inner k loop
    // We can unroll this if register pressure allows, but let's do a clean loop with FMA.
    // We have xmm15 (alpha). We can use ymm15? No, align matters. We use broadcast.
    // Acc is ymm0.
    // w is xmm.
    
    // To use FMA: vfmadd231pd Mem, Reg, Reg
    // We want Acc += w * B[k]
    // We can broadcast w into ymm5.
    
inner_k:
    vbroadcastsd (%rdi), %ymm5      // w = A[k][i]
    vfmadd231pd (%r8), %ymm5, %ymm0 // Acc += w * B[k][j]
    
    decq %r8                        // j --
    subq %r15, %rdi                 // A ptr -= astride
    subq %r14, %r8                  // B ptr -= bstride
    
    cmpq %rcx, %r8                  // Compare k with i? 
    // We loop while k >= i+1.
    // We initialized k = m-1.
    // We decrement k at end of loop.
    // Wait, my pointer sib 'r8' holds address, not k index.
    // We need to track k index or check pointer against &B[i+1][j].
    
    // Let's use a register for k index.
    // We used rdx earlier. Let's bring it back.
    // We need to allocate a register.
    // Current used: rcx(i), rax(j), rbx(&Bi), rdi(&A), r8(&B), r10(n), r11(m), r12(Bbase), r13(Abase), r14(bstride), r15(astride).
    // rdx is free. rsi is free (limit). rbp is free. r9 is free. 
    
    // Rewriting inner_k loop logic correctly with index check.

    // After the loop, we multiply by alpha and store.
    // vmulpd %ymm15_broad, %ymm0, %ymm0
    // vmovupd %ymm0, (%rbx, %rax, 8)

    // Let's refine the generated assembly structure now.

    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Arguments
    // %rdi = m
    // %rsi = n
    // %xmm0 = alpha
    // %rcx = A
    // %r8 = B
    
    movq %rdi, %r11         // r11 = m
    movq %rsi, %r10         // r10 = n
    movq %rcx, %r13         // r13 = A
    movq %r8, %r12          // r12 = B
    
    // Precompute strides
    // bstride = n * 8
    movq %r10, %rcx
    leaq (%rcx, %rcx), %rcx    // 2n
    leaq (%rcx, %rcx), %rcx    // 4n
    leaq (%rcx, %rcx), %rcx    // 8n
    movq %rcx, %r14            // r14 = bstride
    
    // astride = m * 8
    movq %r11, %rcx
    leaq (%rcx, %rcx), %rcx    // 2m
    leaq (%rcx, %rcx), %rcx    // 4m
    leaq (%rcx, %rcx), %rcx    // 8m
    movq %rcx, %r15            // r15 = astride
    
    // Move alpha to ymm15 (broadcast is handled in loop or paddd?)
    // Actually, we can broadcast alpha into ymm15 once.
    vbroadcastsd %xmm0, %ymm15 // ymm15 = alpha

    // Outer loop i: 0 to m-1
    xorl %ecx, %ecx            // rcx = i
    
loop_i:
    cmpq %r11, %rcx
    jge end_loop_i

    // Calculate &B[i][0]
    // We can initialize the pointer to B[i][0]
    movq %rcx, %rdx
    imulq %r14, %rdx           // offset = i * bstride
    leaq (%r12, %rdx), %rbx    // rbx = &B[i][0]
    
    // Loop j over columns
    xorl %eax, %eax            // rax = j
    
    // Vector limit: n - 3
    // We will process 4 elements at a time.
    movq %r10, %rsi
    subq $3, %rsi              // rsi = n - 3
    
loop_j_vec:
    cmpq %rsi, %rax
    jg loop_j_scalar           // if j > n-4 (i.e. j >= n-3), do scalar

    // Acc = B[i][j]
    vmovupd (%rbx, %rax, 8), %ymm0
    
    // Inner loop k from m-1 down to i+1
    // Check if range is empty
    movq %r11, %r9             // r9 = m
    decq %r9                   // r9 = m - 1 (k)
    cmpq %rcx, %r9
    jle vec_finish_agg         // if m-1 <= i, no inner loop
    
    // Calculate Pointer &A[m-1][i]
    // addr = A_base + (m-1)*astride + i*8
    movq %r9, %rdx
    imulq %r15, %rdx           // (m-1)*astride
    leaq (%r13, %rdx), %rdi    // A + ...
    leaq (%rdi, %rcx, 8), %rdi // &A[m-1][i]
    
    // Calculate Pointer &B[m-1][j]
    // addr = B_base + (m-1)*bstride + j*8
    movq %r9, %rdx
    imulq %r14, %rdx           // (m-1)*bstride
    leaq (%r12, %rdx), %r8     // B + ...
    leaq (%r8, %rax, 8), %r8   // &B[m-1][j]
    
    // xmm15 is already alpha (broadcast).
    // But inside the inner loop we only need the summation. Alpha multiplier comes at the end.
    // Reuse ymm5 for broadcast of w.
    
loop_k_vec:
    vbroadcastsd (%rdi), %ymm5 // w = A[k][i]
    vfmadd231pd (%r8), %ymm5, %ymm0 // Acc += w * B[k][j]
    
    decq %r9                   // k--
    subq %r15, %rdi            // A ptr -= astride
    subq %r14, %r8             // B ptr -= bstride
    
    cmpq %rcx, %r9
    jg loop_k_vec              // if k > i, continue. 
    // Note: We need k >= i+1. Loop condition `k > i` is equivalent to `k >= i+1` for integers.

vec_finish_agg:
    // Multiply by alpha
    vmulpd %ymm15, %ymm0, %ymm0 // Acc *= alpha
    
    // Store to B[i][j]
    vmovupd %ymm0, (%rbx, %rax, 8)
    
    addq $4, %rax              // j += 4
    jmp loop_j_vec
    
loop_j_scalar:
    // Handle remaining n % 4 columns
    // We can use same logic but with 1 element? 
    // Or just simply iterate until j == n.
    cmpq %r10, %rax
    jge end_loop_j
    
    // Process one element (j)
    // Acc = B[i][j]
    vmovsd (%rbx, %rax, 8), %xmm0
    
    // Inner loop k
    movq %r11, %r9             // k = m-1
    decq %r9
    cmpq %rcx, %r9
    jle scalar_finish_agg
    
    // Pointers
    // A ptr
    movq %r9, %rdx
    imulq %r15, %rdx
    leaq (%r13, %rdx), %rdi
    leaq (%rdi, %rcx, 8), %rdi
    
    // B ptr
    movq %r9, %rdx
    imulq %r14, %rdx
    leaq (%r12, %rdx), %r8
    leaq (%r8, %rax, 8), %r8
    
loop_k_scalar:
    vmovsd (%rdi), %xmm5       // w = A[k][i]
    vmovsd (%r8), %xmm6       // b = B[k][j]
    vfmadd231sd %xmm6, %xmm5, %xmm0
    
    decq %r9
    subq %r15, %rdi
    subq %r14, %r8
    
    cmpq %rcx, %r9
    jg loop_k_scalar
    
scalar_finish_agg:
    vmulsd %xmm15, %xmm0, %xmm0 // Use low part of ymm15 (which is alpha)
    vmovsd %xmm0, (%rbx, %rax, 8)
    
    incq %rax // j++
    jmp loop_j_scalar
    
end_loop_j:
    incq %rcx // i++
    jmp loop_i

end_loop_i:
    // Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .note.GNU-stack,"",@progbits
