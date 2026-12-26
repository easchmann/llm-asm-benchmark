# x86-64 assembly implementation of GEMM
# C = alpha * A * B + beta * C
# A is ni x nk, B is nk x nj, C is ni x nj, all row-major
# System V calling convention:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %rcx = alpha (in %xmm0? No, alpha is double so in %xmm0? Wait, let me check)
#   Actually for doubles in System V:
#   %rdi, %rsi, %rdx, %rcx, %r8, %r9 are integer args
#   %xmm0, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5 are float/double args
#   But wait, we have 7 arguments: ni, nj, nk (ints), alpha, beta (doubles), C, A, B (pointers)
#   So:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8 = A
#   %r9 = B
#   
# Let me re-check: The function signature is:
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# 
# Integer args: ni, nj, nk, C, A, B -> %rdi, %rsi, %rdx, %rcx, %r8, %r9
# Floating point args: alpha, beta -> %xmm0, %xmm1
# 
# Wait, that's 6 integer args and 2 float args. Let me count:
# ni (1), nj (2), nk (3), alpha (4), beta (5), C (6), A (7), B (8)
# Integers: ni, nj, nk, C, A, B = 6 -> %rdi, %rsi, %rdx, %rcx, %r8, %r9
# Floats: alpha, beta = 2 -> %xmm0, %xmm1
# 
# Yes, that's correct.

    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    
    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C
    # %r8 = A
    # %r9 = B
    
    # Move to callee-saved registers
    movq    %rdi, %r12    # ni
    movq    %rsi, %r13    # nj
    movq    %rdx, %r14    # nk
    movq    %rcx, %r15    # C
    movq    %r8, %rbx     # A
    movq    %r9, %r11     # B
    
    # Check if any dimension is zero (though problem says at least 1)
    cmpq    $0, %r12
    jle     .Lend
    cmpq    $0, %r13
    jle     .Lend
    cmpq    $0, %r14
    jle     .Lend
    
    # We'll implement a simple triple loop
    # for i = 0 to ni-1
    #   for j = 0 to nj-1
    #     sum = 0.0
    #     for k = 0 to nk-1
    #       sum += A[i*nk+k] * B[k*nj+j]
    #     C[i*nj+j] = alpha * sum + beta * C[i*nj+j]
    
    # Outer loop: i
    movq    $0, %r10      # i
    .Louter_loop:
    cmpq    %r12, %r10
    jge     .Lend
    
    # Row pointer for A: A + i * nk * 8
    movq    %r10, %rax
    imulq   %r14, %rax    # rax = i * nk
    imulq   $8, %rax      # rax = i * nk * 8
    addq    %rbx, %rax    # rax = &A[i*nk]
    movq    %rax, %r8     # save A row pointer in r8 (overwrite original, we'll recompute if needed)
    
    # Row pointer for C: C + i * nj * 8
    movq    %r10, %rax
    imulq   %r13, %rax    # rax = i * nj
    imulq   $8, %rax      # rax = i * nj * 8
    addq    %r15, %rax    # rax = &C[i*nj]
    movq    %rax, %r10    # save C row pointer... wait, we need r10 for i
    # Let's use different registers
    
    # Let me reorganize:
    # r12 = ni, r13 = nj, r14 = nk, r15 = C, rbx = A, r11 = B
    # r10 = i (loop variable)
    # We need registers for: A_row, C_row, B_col, j, k, sum, temp
    
    # Let me use:
    # r10 = i
    # rax = A_row pointer (computed each i iteration)
    # rbx = A (keep original)
    # r11 = B
    # r15 = C
    
    # Actually, let me just compute pointers in the loop body
    
    # Reset for this i
    movq    %r10, %rax
    imulq   %r14, %rax    # i * nk
    imulq   $8, %rax
    addq    %rbx, %rax    # A_row = &A[i*nk]
    
    movq    %r10, %rdx
    imulq   %r13, %rdx    # i * nj
    imulq   $8, %rdx
    addq    %r15, %rdx    # C_row = &C[i*nj]
    
    # Inner loop: j
    movq    $0, %r9       # j
    .Lmid_loop:
    cmpq    %r13, %r9
    jge     .Lnext_i
    
    # For each j, compute sum = sum_k A[i,k] * B[k,j]
    # B_col = &B[0*nj + j] = B + j * 8
    movq    %r9, %rax
    imulq   $8, %rax
    addq    %r11, %rax    # B_col = &B[j] (column j of B, stride is nj)
    
    # A_row is at the current position (i*nk + k, k starts at 0)
    # We need to iterate k from 0 to nk-1
    # A[k] is at A_row + k * 8 (contiguous)
    # B[k] is at B_col + k * nj * 8
    
    movq    %rax, %rdx    # save B_col in rdx
    movq    $0.0, %xmm2   # sum = 0.0
    
    movq    $0, %r9       # k... wait, r9 is used for j
    # Let me use different registers
    
    # r9 = j (from mid loop)
    # We need a register for k
    # Let's use %r8 for k
    
    movq    %rax, %rdx    # B_col in rdx
    # A_row is in... we lost it. Let me recompute or save.
    
    # I'm getting confused with register usage. Let me redo this more carefully.
    
    # Save all callee-saved: rbx, rbp, r12-r15
    # Available: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    
    # Constants: ni, nj, nk, alpha, beta, C, A, B
    # Loop vars: i, j, k
    # Pointers: A_row, B_col, C_elem
    # Accumulator: sum
    
    # This is getting complex. Let me use a cleaner approach.
    
    # For each (i,j), compute the dot product of row i of A and column j of B.
    
    # Let me restart the logic with cleaner register allocation:
    
    # r12 = ni, r13 = nj, r14 = nk, r15 = C, rbx = A, r11 = B
    # r10 = i
    # rax = scratch
    # rcx = scratch  
    # rdx = scratch
    # rsi = j
    # rdi = k
    # r8  = A_row_ptr
    # r9  = B_col_ptr
    
    # Recompute A_row and C_row for current i
    movq    %r10, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    addq    %rbx, %rax
    movq    %rax, %r8       # r8 = A_row
    
    movq    %r10, %rax
    imulq   %r13, %rax
    imulq   $8, %rax
    addq    %r15, %rax
    movq    %rax, %rcx      # rcx = C_row
    
    # Mid loop: j from 0 to nj-1
    movq    $0, %rsi         # j
    .Lmid_loop_v2:
    cmpq    %r13, %rsi
    jge     .Lnext_i_v2
    
    # B_col = B + j * 8
    movq    %rsi, %rax
    imulq   $8, %rax
    addq    %r11, %rax
    movq    %rax, %r9        # r9 = B_col
    
    # Compute dot product: sum = 0; for k=0..nk-1: sum += A_row[k] * B_col[k]
    # A_row[k] = A_row + k*8 (contiguous)
    # B_col[k] = B_col + k*nj*8
    
    movsd   $0.0, %xmm2     # sum = 0.0
    movq    $0, %rdi         # k = 0
    .Linner_loop_v2:
    cmpq    %r14, %rdi
    jge     .Lapply_c_v2
    
    # Load A_row[k]
    movq    %rdi, %rax
    imulq   $8, %rax
    addq    %r8, %rax
    movsd   (%rax), %xmm3    # xmm3 = A[i,k]
    
    # Load B_col[k] = B + (k*nj + j)*8
    movq    %rdi, %rax
    imulq   %r13, %rax
    imulq   $8, %rax
    addq    %rsi, %rax       # k*nj + j
    imulq   $8, %rax
    addq    %r11, %rax
    movsd   (%rax), %xmm4    # xmm4 = B[k,j]
    
    # Multiply and add
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2     # sum += A[i,k] * B[k,j]
    
    incq    %rdi
    jmp     .Linner_loop_v2
    
    .Lapply_c_v2:
    # C[i,j] = alpha * sum + beta * C[i,j]
    # C[i,j] is at C_row + j*8
    movq    %rsi, %rax
    imulq   $8, %rax
    addq    %rcx, %rax
    movsd   (%rax), %xmm3    # xmm3 = C[i,j]
    mulsd   %xmm1, %xmm3     # xmm3 = beta * C[i,j]
    
    mulsd   %xmm0, %xmm2     # xmm2 = alpha * sum
    addsd   %xmm3, %xmm2     # xmm2 = alpha * sum + beta * C[i,j]
    
    movsd   %xmm2, (%rax)    # C[i,j] = xmm2
    
    incq    %rsi
    jmp     .Lmid_loop_v2
    
    .Lnext_i_v2:
    incq    %r10
    jmp     .Louter_loop_v2_check
    
    .Louter_loop_v2_check:
    cmpq    %r12, %r10
    jl      .Louter_loop_v2
    
    .Lend:
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gemm, .-gemm
