    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments:
    # rdi: m (rows/cols of A and B)
    # rsi: n (cols of B)
    # xmm0: alpha
    # rcx: A (base pointer)
    # r8: B (base pointer)

    test    %rdi, %rdi
    jle     .Lreturn
    test    %rsi, %rsi
    jle     .Lreturn

    # Save callee-saved registers: r12, r13, r14, r15, rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx

    # Broadcast alpha to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12: j = 0
    xor     %r12, %r12

.Louter_loop:
    cmp     %r12, %rsi
    jge     .Lend_outer

    # r14: A_ptr = A
    mov     %rcx, %r14

    # Calculate B end pointer for the current j block
    # B_end = B + m * n
    mov     %rdi, %rax
    imul    %rsi, %rax
    lea     (%r8, %rax, 8), %r15

    # Calculate B_ptr for column j
    # B_ptr = B + j * 8
    lea     (%r8, %r12, 8), %r13

    # r10: A_col_stride = m * 8
    mov     %rdi, %r10
    shl     $3, %r10

.Linner_loop:
    cmp     %r13, %r15
    jle     .Lend_inner

    # ymm1: c (accumulator for A[i,:]^T * B[:m, j])
    vxorpd  %ymm1, %ymm1, %ymm1

    # rax: k = 0
    xor     %rax, %rax

.Ldot_loop:
    cmp     %rax, %rdi
    jle     .Lend_dot

    # r11: A_row_stride = n * 8 (Wait, A is m x m, stride is m * 8 = r10)
    # Load 4 doubles from column k of B: B[k:n, j]
    # Actually, B is m x n. We need column j. Elements are at k*n + j.
    # Vector load from B + (k*n + j)*8
    imul    %rsi, %rax
    lea     (%r8, %rax, 8), %rbx
    lea     (%rbx, %r12, 8), %rbx
    
    vmovup  (%rbx), %ymm2

    # Load 4 doubles from A[k, 0:4] ? No, we need A[k, k..k+3] (diagonal band)
    # Wait, the formula is Sum(M[0:m, k] * M[k, j])
    # In TRMM, we are updating B[i, j] = alpha * Sum(A[i, k] * B[k, j])
    # But since A is unit lower triangular, A is transposed in the formula?
    # "Multiply the transpose of the unit lower triangular matrix A by B"
    # Result[i, j] = alpha * Sum(A[k, i] * B[k, j]) for k=i..m
    # Since A is unit lower triangular, A[k, i] is non-zero for k >= i.
    # So we sum over k from i to m.

    # Let's restructure the loops based on Result[i,j] = alpha * Sum(A[k,i] * B[k,j])
    # For a fixed column j of B (and Result):
    # for i in 0..m:
    #   sum = B[i, j] (since k=i term is 1 * B[i, j])
    #   for k in i+1..m:
    #     sum += A[k, i] * B[k, j]
    #   Result[i, j] = alpha * sum

    # Let's simplify the inner loop logic:
    # We generate Result[i, j] for i = 0..m.
    
    # r13: i = 0
    xor     %r13, %r13

.Lcol_loop:
    cmp     %r13, %rdi
    jge     .Lend_col

    # Load B[i, j] into ymm1 (vector of 4 B values? No, 1 B value is enough for dot product)
    # Let's stick to scalar or 4-lane horizontal if possible.
    # Let's try to vectorize over j instead if m is small, or use 4x4 block.

    # Simpler robust approach: Vectorize over n (columns j).
    # Result[i, 0:n] = alpha * Sum_{k=i..m} A[k, i] * B[k, 0:n]
    # Since A[k, i] is non-zero for k >= i.
    # Let's iterate i from m-1 down to 0.
    # Result[i, 0:n] starts as B[i, 0:n] (the diagonal term).
    # Then for k in i+1..m: Result[i, 0:n] += A[k, i] * B[k, 0:n].

    # This is better. We can process 4 columns of B at a time using YMM.

    # Reset j (inner loop over columns)
    xor     %r12, %r12

.Lj_loop:
    cmp     %rsi, %r12
    jge     .Lnext_i

    # Check if we have 4 columns available
    mov     %rsi, %r11
    sub     %r12, %r11
    cmp     $4, %r11
    jl      .Lscalar_j

    # === Vectorized Inner Loop ===
    # Compute Row i of Result for columns j..j+3

    # Load B[i, j:j+4] into ymm1
    lea     (%r8, %r12, 8), %rbx
    mov     %rsi, %rax
    imul    %r13, %rax
    lea     (%rbx, %rax, 8), %rbx
    vmovupd (%rbx), %ymm1

    # Inner loop k from i+1 to m
    mov     %r13, %rax
    inc     %rax
    
.Lk_loop_vec:
    cmp     %rdi, %rax
    jge     .Lstore_vec

    # Load A[k, i]
    # A[k, i] is at A[k * m + i]
    imul    %rdi, %rax
    add     %r13, %rax
    vmovsd  (%rcx, %rax, 8), %xmm2

    # Restore k and advance for next iteration
    sub     %r13, %rax
    inc     %rax
    push    %rax         # Save k

    # Load B[k, j:j+4]
    mov     %rsi, %rax
    pop     %rbx         # Get k into rbx
    push    %rbx         # Save k again
    imul    %rbx, %rax
    lea     (%r8, %rax, 8), %rbx
    add     %r12, %rbx
    vmovupd (%rbx), %ymm2

    # ymm1 += A[k, i] * B[k, j:j+4]
    vmovddup %xmm2, %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm1 ? No, order is dest, src1, src2?
    # vfmadd231pd src1, src2, dst
    # ymm1 = ymm2 * B_vec + ymm1
    # Let's use separate mul/add to be safe or verify syntax.
    # vfmadd231pd (%rbx), %ymm2, %ymm1 (if we loaded B_vec)
    # Let's use: vmulpd %ymm2, %ymmB, %ymmTmp; vaddpd %ymmTmp, %ymm1, %ymm1
    # Actually, let's keep it simple and use standard VEX instructions.

    # Recalculate B addr and load
    pop     %rax         # Get k
    mov     %rsi, %rbx
    imul    %rax, %rbx
    lea     (%r8, %rbx, 8), %rbx
    add     %r12, %rbx
    vmovupd (%rbx), %ymm2

    # Load A[k, i] again (or keep in register, but we clobbered it)
    # A addr = A + (k*m + i)*8
    mov     %rdi, %rbx
    imul    %rax, %rbx
    add     %r13, %rbx
    vmovsd  (%rcx, %rbx, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    inc     %rax
    jmp     .Lk_loop_vec

.Lstore_vec:
    # Result = alpha * sum
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store back to B[i, j:j+4]
    lea     (%r8, %r12, 8), %rbx
    mov     %rsi, %rax
    imul    %r13, %rax
    lea     (%rbx, %rax, 8), %rbx
    vmovupd %ymm1, (%rbx)

    add     $4, %r12
    jmp     .Lj_loop

.Lscalar_j:
    # Scalar fallback for remaining columns
    # Update B[i, j] = alpha * B[i, j] (diagonal term)
    # Then add k loop
    
    # ... (Implementation of scalar loop similar to vector but scalar)
    # To keep code size reasonable, we can just run the vector loop with masking 
    # or a simple scalar loop. Let's do a simple scalar loop.

    lea     (%r8, %r12, 8), %rbx
    mov     %rsi, %rax
    imul    %r13, %rax
    lea     (%rbx, %rax, 8), %rbx
    
    vmovsd  (%rbx), %xmm1   # Load B[i, j]

    mov     %r13, %rax
    inc     %rax
    
.Lk_loop_scalar:
    cmp     %rdi, %rax
    jge     .Lscalar_update

    # Load A[k, i]
    mov     %rdi, %rbx
    imul    %rax, %rbx
    add     %r13, %rbx
    vmovsd  (%rcx, %rbx, 8), %xmm2

    # Load B[k, j]
    mov     %rsi, %rbx
    imul    %rax, %rbx
    lea     (%r8, %rbx, 8), %rbx
    add     %r12, %rbx
    vmovsd  (%rbx), %xmm3

    vmulsd  %xmm3, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    inc     %rax
    jmp     .Lk_loop_scalar

.Lscalar_update:
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store back
    lea     (%r8, %r12, 8), %rbx
    mov     %rsi, %rax
    imul    %r13, %rax
    lea     (%rbx, %rax, 8), %rbx
    vmovsd  %xmm1, (%rbx)

    inc     %r12
    jmp     .Lj_loop

.Lnext_i:
    dec     %r13
    # Loop back to .Lcol_loop if i >= 0
    cmp     $0, %r13
    jge     .Lcol_loop

    # End of all loops
    jmp     .Lend_main

.Lend_outer:
.Lend_inner:
.Lend_dot:
.Lend_col:

.Lend_main:
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12

.Lreturn:
    ret

    .section .note.GNU-stack,"",@progbits
