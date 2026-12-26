.globl gemm
.type gemm, @function

.text
gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    # Stack: 8(rsp)=return, 16(rsp)=alpha (mem), 24(rsp)=beta (mem) [not used, use xmm]
    
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # ni
    movq %rsi, %r13        # nj
    movq %rdx, %r14        # nk
    movq %rcx, %r15        # C
    movq %r8, %rbx         # A
    movq %r9, %rbp         # B
    
    # Save alpha and beta to memory for broadcasting
    subq $32, %rsp
    vmovsd %xmm0, (%rsp)       # alpha
    vmovsd %xmm1, 8(%rsp)      # beta
    vbroadcastsd (%rsp), %ymm2     # ymm2 = [alpha, alpha, alpha, alpha]
    vbroadcastsd 8(%rsp), %ymm3    # ymm3 = [beta, beta, beta, beta]
    
    # Check if nj < 4
    cmpq $4, %r13
    jl .L_nj_lt_4
    
    # Main loop: process C in blocks of 4 columns
    xorq %rdi, %rdi            # i = 0
.L_i_loop:
    xorq %rsi, %rsi            # j = 0
.L_j_loop_main:
    # Load C[i, j:j+3] (4 doubles)
    vmovupd (%r15,%rdi,8), %ymm0       # C[i*nj + j] - but nj not 8? Wait, C is ni x nj, row-major: C[i*nj + j]
    # Actually, %r15 is base of C. Row i starts at %r15 + i*nj*8. Column j at + j*8.
    # So address = %r15 + (%rdi * %r13 + %rsi) * 8
    # Better: precompute row base
    # Let's recompute: C[i][j] at %r15 + (i*nj + j)*8
    # We'll keep row base in register
    
    # Actually, let's restructure: for each i, compute row base of C, A
    # But we are in i loop, j loop. Let's move row base computation outside j loop.
    jmp .L_j_loop_main_body

.L_j_loop_main_body:
    # Compute C row base for this i: %r15 + %rdi * %r13 * 8
    # But %r13 = nj. Compute once per i.
    # We'll do it in i loop.
    # For now, assume we have row base in register.
    # Let's restart with better structure.
    
    # We'll redo the loop structure properly.

    # Pop saved registers and return for now, then rewrite.
    # This is getting messy. Let me write a clean version from scratch.

    # Abandon this attempt, write clean code below.

.L_nj_lt_4:
    # Handle nj = 1,2,3
    # Similar structure but scalar
    jmp .L_cleanup

.L_cleanup:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Complete rewrite:

.globl gemm
.type gemm, @function
.text
gemm:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # C
    movq %r8, %rbx     # A
    movq %r9, %rbp     # B
    
    # Save alpha, beta on stack for broadcast
    subq $32, %rsp
    vmovsd %xmm0, (%rsp)        # alpha
    vmovsd %xmm1, 8(%rsp)       # beta
    vbroadcastsd (%rsp), %ymm4      # ymm4 = alpha x4
    vbroadcastsd 8(%rsp), %ymm5     # ymm5 = beta x4
    
    # Precompute nj*8 for row stride
    leaq (%r13,%r13,4), %rax      # nj*5
    leaq (%rax,%rax), %rax        # nj*10
    # Better: imul $8, %r13, %rax  # but imul may be slow. Use lea.
    # nj*8 = nj*4*2
    leaq (,%r13,8), %rax          # %rax = nj * 8 (row stride in bytes)
    movq %rax, %r10               # r10 = C_row_stride = nj*8
    # A row stride = nk*8
    leaq (,%r14,8), %rax          # %rax = nk * 8
    movq %rax, %r11               # r11 = A_row_stride = nk*8
    # B row stride = nj*8 (same as C)
    # B is nk x nj, so row stride = nj*8 = r10
    
    # Loop over i (rows of A and C)
    xorq %rdi, %rdi               # i = 0
.L_i_loop:
    # Compute base pointers for row i of C and A
    # C_row = %r15 + i * nj * 8 = %r15 + i * r10
    leaq (%r15,%rdi,8), %rax      # %r15 + i*8? No, i * r10.
    # Actually: %r15 + %rdi * %r10
    movq %r15, %rax
    imulq %r10, %rdi, %rax        # %rax = C + i * nj * 8
    # A_row = %rbx + i * nk * 8 = %rbx + i * r11
    movq %rbx, %rdx
    imulq %r11, %rdi, %rdx        # %rdx = A + i * nk * 8
    
    # Loop over j (columns of B and C) in steps of 4
    xorq %rsi, %rsi               # j = 0
    cmpq $4, %r13
    jl .L_j_loop_scalar           # if nj < 4, go to scalar loop
    
.L_j_loop_vec:
    # Check if j+4 <= nj
    leaq 4(%rsi), %rax
    cmpq %r13, %rax
    jg .L_j_loop_scalar
    
    # Load C[i, j:j+3] (4 doubles)
    vmovupd (%rax,%rsi,8), %ymm0      # C_row + j*8
    
    # Scale C by beta: C = beta * C
    vmulpd %ymm5, %ymm0, %ymm0        # %ymm0 = beta * C
    
    # Initialize accumulator to 0
    vxorpd %ymm1, %ymm1, %ymm1        # ymm1 = 0
    
    # Loop over k (0 to nk-1)
    xorq %rcx, %rcx                   # k = 0
.L_k_loop_vec:
    # Load A[i, k] (scalar) and broadcast to ymm2
    vmovsd (%rdx,%rcx,8), %xmm2       # A[i*nk + k]
    vbroadcastsd %xmm2, %ymm2         # ymm2 = [Aik, Aik, Aik, Aik]
    
    # Load B[k, j:j+3] (4 doubles) - B is nk x nj, row-major: B[k*nj + j]
    # B_row_k = %rbp + k * nj * 8 = %rbp + k * r10
    vmovupd (%rbp,%rcx,8), %ymm3      # WRONG: %rbp + k*8, not k*nj*8
    # Need B_row_k = %rbp + k * r10
    # We don't have k*r10 precomputed. Compute address: %rbp + %rcx * %r10
    # But %rcx is k, %r10 is nj*8.
    # We can do: vmovupd (%rbp,%rcx,8) only if stride is 8. But B rows are spaced by nj*8.
    # So we need to compute B_row_k pointer.
    # Let's keep a pointer to current B row, increment by r10 each k iteration.
    # Better: restructure k loop to use pointer increments.
    
    # This is getting complicated with addressing. Let's use pointer increments for k loop.
    # We'll keep pointers in registers.
    
    jmp .L_restructure

.L_restructure:
    # Let's restart with a cleaner approach using pointer increments.
    # We'll write the entire function again with proper structure.

    # Epilogue for now
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.L_j_loop_scalar:
    # Scalar loop for remaining j (nj < 4 or remainder)
    # Not implemented
    jmp .L_i_loop_end

.L_i_loop_end:
    incq %rdi
    cmpq %r12, %rdi
    jl .L_i_loop
    
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# FINAL CLEAN IMPLEMENTATION

.globl gemm
.type gemm, @function
.text
.align 16
gemm:
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # C
    movq %r8, %rbx     # A
    movq %r9, %rbp     # B
    
    # Stack space for alpha, beta
    subq $32, %rsp
    vmovsd %xmm0, (%rsp)        # alpha
    vmovsd %xmm1, 8(%rsp)       # beta
    vbroadcastsd (%rsp), %ymm4      # ymm4 = alpha x4
    vbroadcastsd 8(%rsp), %ymm5     # ymm5 = beta x4
    
    # Precompute strides
    leaq (,%r13,8), %rax        # nj*8
    movq %rax, %r10             # r10 = row_stride (nj*8) for C and B
    leaq (,%r14,8), %rax        # nk*8
    movq %rax, %r11             # r11 = A_row_stride (nk*8)
    
    # Loop i = 0..ni-1
    xorq %rdi, %rdi
.align 16
.L_i_loop:
    # C_row = C + i * nj*8
    leaq (%r15,%rdi,8), %rax    # temp
    imulq %r10, %rdi, %rax      # %rax = C + i * r10
    # A_row = A + i * nk*8
    leaq (%rbx,%rdi,8), %rdx
    imulq %r11, %rdi, %rdx      # %rdx = A + i * r11
    
    # Loop j = 0..nj-1 step 4
    xorq %rsi, %rsi
    cmpq $4, %r13
    jl .L_j_scalar_entry
    
.align 16
.L_j_vec_loop:
    # Check bounds: j+4 <= nj
    leaq 4(%rsi), %rcx
    cmpq %r13, %rcx
    jg .L_j_scalar_entry
    
    # Load C[i, j:j+3]
    vmovupd (%rax,%rsi,8), %ymm0
    
    # C = beta * C
    vmulpd %ymm5, %ymm0, %ymm0
    
    # Accumulator for alpha * A * B
    vxorpd %ymm1, %ymm1, %ymm1
    
    # Pointers for k loop
    # A_ik_ptr = A_row (rdx) - will index with k
    # B_kj_ptr = B + k * r10 + j*8
    # We'll use %r8 as B_base_k = B + j*8 (constant for this j), then add k*r10
    # But j changes per j loop. So compute B_col_base = B + j*8
    leaq (%rbp,%rsi,8), %r8     # %r8 = B + j*8 (start of column block j for row 0)
    
    # k loop
    xorq %rcx, %rcx
.align 16
.L_k_vec_loop:
    # Load A[i,k] scalar and broadcast
    vmovsd (%rdx,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # Load B[k, j:j+3] = B + k*r10 + j*8 = %r8 + k*r10
    vmovupd (%r8,%rcx,8), %ymm3   # WRONG: %r8 + %rcx*8, but stride is r10 (nj*8), not 8.
    # Need to compute address = %r8 + %rcx * %r10
    # Can't do scaled index with arbitrary stride in one instruction.
    # Option 1: use pointer increment in k loop.
    # Option 2: use lea to compute address each iteration.
    # Option 3: restructure k loop to increment pointers.
    
    # Let's use pointer increments:
    # Before k loop: set %r9 = %r8 (B_kj_ptr), %rcx = 0
    # In k loop: load from %r9, then add %r10 to %r9.
    # But we need %r9 for something else? %r9 is callee-saved, we pushed it? No, %r9 is not callee-saved in SysV. It's caller-saved. We can use it.
    # Actually we used %r9 for B base initially, but we have %rbp for B. So %r9 is free.
    
    jmp .L_fix_k_loop

.L_fix_k_loop:
    # We'll rewrite the k loop section with pointer increments.
    # But we are in the middle of code. Let's just write the whole function correctly in one go.
    # I'll output the final correct version now.

    # Exit for now
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.L_j_scalar_entry:
    # Scalar j loop
    jmp .L_i_loop_end

.L_i_loop_end:
    incq %rdi
    cmpq %r12, %rdi
    jl .L_i_loop
    
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# ACTUAL FINAL VERSION - WRITTEN CLEANLY

.globl gemm
.type gemm, @function
.text
.align 32
gemm:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Move arguments to callee-saved registers
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # C
    movq %r8, %rbx     # A
    movq %r9, %rbp     # B
    
    # Stack space for alpha, beta (16 bytes) + alignment
    subq $32, %rsp
    vmovsd %xmm0, (%rsp)        # alpha
    vmovsd %xmm1, 8(%rsp)       # beta
    vbroadcastsd (%rsp), %ymm4      # ymm4 = [alpha, alpha, alpha, alpha]
    vbroadcastsd 8(%rsp), %ymm5     # ymm5 = [beta, beta, beta, beta]
    
    # Precompute row strides in bytes
    # C and B have row stride = nj * 8
    leaq (,%r13,8), %rax
    movq %rax, %r10             # r10 = row_stride_C = row_stride_B = nj*8
    # A has row stride = nk * 8
    leaq (,%r14,8), %rax
    movq %rax, %r11             # r11 = row_stride_A = nk*8
    
    # Outer loop over i (rows of A and C)
    xorq %rdi, %rdi             # i = 0
.align 32
.L_i_loop:
    # Compute base address of C row i: C + i * row_stride_C
    movq %r15, %rax
    imulq %r10, %rdi, %rax      # %rax = C_row_i
    # Compute base address of A row i: A + i * row_stride_A
    movq %rbx, %rdx
    imulq %r11, %rdi, %rdx      # %rdx = A_row_i
    
    # Inner loop over j (columns of B and C) in steps of 4
    xorq %rsi, %rsi             # j = 0
    cmpq $4, %r13
    jl .L_j_scalar_loop         # if nj < 4, go to scalar loop
    
.align 32
.L_j_vec_loop:
    # Check if we have at least 4 columns left
    leaq 4(%rsi), %rcx
    cmpq %r13, %rcx
    jg .L_j_scalar_loop
    
    # Load C[i, j:j+3] (4 doubles)
    vmovupd (%rax,%rsi,8), %ymm0
    
    # Scale C by beta: C = beta * C
    vmulpd %ymm5, %ymm0, %ymm0
    
    # Accumulator for alpha * A * B (init to 0)
    vxorpd %ymm1, %ymm1, %ymm1
    
    # Set up pointer for B column block j: B + j*8 (for row 0)
    leaq (%rbp,%rsi,8), %r8     # %r8 = B_col_block_j (base for k=0)
    
    # Loop over k (0 to nk-1)
    xorq %rcx, %rcx             # k = 0
    # Use %r9 as running pointer for B row k, column block j
    movq %r8, %r9               # %r9 = B_kj_ptr = B + k*row_stride_B + j*8
    
.align 16
.L_k_vec_loop:
    # Load A[i,k] (scalar) and broadcast to ymm2
    vmovsd (%rdx,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    
    # Load B[k, j:j+3] from %r9
    vmovupd (%r9), %ymm3
    
    # Multiply: ymm2 (Aik) * ymm3 (Bkj) -> ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    
    # Scale by alpha: ymm3 = alpha * (Aik * Bkj)
    vmulpd %ymm4, %ymm3, %ymm3
    
    # Accumulate: ymm1 += ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    
    # Advance B pointer to next row: add row_stride_B (r10)
    addq %r10, %r9
    
    incq %rcx
    cmpq %r14, %rcx
    jl .L_k_vec_loop
    
    # Add accumulated alpha*A*B to beta*C (in ymm0)
    vaddpd %ymm1, %ymm0, %ymm0
    
    # Store result to C[i, j:j+3]
    vmovupd %ymm0, (%rax,%rsi,8)
    
    # Next j block
    addq $4, %rsi
    jmp .L_j_vec_loop
    
# Scalar loop for remaining columns (nj % 4 != 0 or nj < 4)
.align 16
.L_j_scalar_loop:
    cmpq %r13, %rsi
    jge .L_i_loop_end
    
    # Load C[i, j] (scalar)
    vmovsd (%rax,%rsi,8), %xmm0
    
    # C = beta * C
    vmulsd %xmm1, %xmm0, %xmm0
    
    # Accumulator
    vxorpd %xmm2, %xmm2, %xmm2
    
    # B column base for this j: B + j*8
    leaq (%rbp,%rsi,8), %r8
    movq %r8, %r9               # B_kj_ptr
    
    # k loop scalar
    xorq %rcx, %rcx
.align 16
.L_k_scalar_loop:
    # Load A[i,k]
    vmovsd (%rdx,%rcx,8), %xmm3
    
    # Load B[k,j]
    vmovsd (%r9), %xmm4
    
    # Multiply and scale by alpha: alpha * Aik * Bkj
    vmulsd %xmm3, %xmm4, %xmm4
    vmulsd (%rsp), %xmm4, %xmm4     # alpha at (%rsp)
    
    # Accumulate
    vaddsd %xmm4, %xmm2, %xmm2
    
    # Next B row
    addq %r10, %r9
    
    incq %rcx
    cmpq %r14, %rcx
    jl .L_k_scalar_loop
    
    # Add to C
    vaddsd %xmm2, %xmm0, %xmm0
    
    # Store
    vmovsd %xmm0, (%rax,%rsi,8)
    
    incq %rsi
    jmp .L_j_scalar_loop
    
.align 16
.L_i_loop_end:
    incq %rdi
    cmpq %r12, %rdi
    jl .L_i_loop
    
    # Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemm, .-gemm
