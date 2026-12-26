.section .text
.global trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# Computes B = alpha * A^T * B
# A is m x m unit lower triangular (row-major, diag=1, lower part stored)
# B is m x n (row-major, overwritten)
# Uses AVX2 (256-bit YMM registers, 4 doubles per vector)

trmm:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument mapping (System V AMD64 ABI):
    # %rdi = m, %rsi = n, %rdx = alpha (passed in xmm0), %rcx = A, %r8 = B
    movq    %rdi, %rbx        # %rbx = m
    movq    %rsi, %r12        # %r12 = n
    movq    %rcx, %r13        # %r13 = A
    movq    %r8,  %r14        # %r14 = B
    vmovsd  %xmm0, %xmm15     # %xmm15 = alpha (keep in xmm15 for broadcasting)

    # Broadcast alpha to ymm15 (4 doubles)
    vbroadcastsd %xmm15, %ymm15

    # Constants
    movq    $8, %rax          # sizeof(double)
    imulq   %rbx, %rax        # %rax = m * 8 = lda_bytes (row stride of A in bytes)
    movq    %rax, %rbp        # %rbp = lda_bytes
    imulq   %r12, %rax        # %rax = n * 8 = ldb_bytes (row stride of B in bytes)
    movq    %rax, %r15        # %r15 = ldb_bytes

    # Pointers to current row
    movq    %r13, %rsi        # %rsi = A_row = A
    movq    %r14, %rdi        # %rdi = B_row = B

    # Loop over i = 0 .. m-1
    xorq    %rcx, %rcx        # %rcx = i = 0
.L_outer_loop:
    cmpq    %rbx, %rcx
    jge     .L_outer_done

    # --- Vectorized part: process 4 columns at a time ---
    xorq    %rdx, %rdx        # %rdx = j = 0
.L_vec_loop:
    leaq    (%rdx, %rdx, 1), %rax   # %rax = 2*j (just for increment, we use j*8 for byte offset)
    cmpq    %r12, %rdx
    jge     .L_vec_done

    # Load B[i, j:j+3] (4 doubles)
    vmovupd (%rdi, %rdx, 8), %ymm0      # %ymm0 = B[i, j..j+3]

    # Initialize sum = alpha * B[i, j:j+3]
    vmulpd  %ymm15, %ymm0, %ymm1        # %ymm1 = sum_vec

    # Inner loop over k = 0 .. i-1
    testq   %rcx, %rcx
    jz      .L_store_vec                # if i==0, skip inner loop

    xorq    %r8, %r8                    # %r8 = k = 0
.L_inner_vec_loop:
    # Load A[i, k] (scalar) and broadcast to ymm
    vmovsd  (%rsi, %r8, 8), %xmm2       # load A[i,k]
    vbroadcastsd %xmm2, %ymm2           # broadcast to 4 lanes

    # Load B[k, j:j+3]
    vmovupd (%r14, %r8, 8), %ymm3       # B[k, j..j+3] -- wait, %r14 is base of B, but we need row k
    # Correction: B_row_k = B + k * ldb_bytes = %r14 + %r8 * %r15
    # %r14 is base B, %r15 is ldb_bytes
    leaq    (%r14, %r8, 8), %r9         # %r9 = B + k*8 (wrong stride)
    # Actually, ldb_bytes = n*8, so row k starts at B + k * ldb_bytes
    # We have %r15 = ldb_bytes. Compute address: %r14 + %r8 * %r15
    # But %r8 is k, we can use scaled index: (%r14, %r8, 8) only works if ldb_bytes=8, but it's n*8.
    # So we must compute base address for row k.
    # Let's keep a register for B_base = %r14. Row k address = %r14 + k * %r15.
    # Since %r15 is not 8, we can't use scaled index directly in addressing mode.
    # We'll compute it in a register.
    movq    %r14, %r9
    addq    %r8, %r9            # %r9 = %r14 + %r8? No, need multiply.
    # Better: precompute row pointers? Or use lea with scale 1 and multiply.
    # Since inner loop is short (i <= m), we can compute address each time.
    imulq   %r15, %r8, %r9      # %r9 = k * ldb_bytes
    addq    %r14, %r9           # %r9 = B + k * ldb_bytes = &B[k,0]
    vmovupd (%r9, %rdx, 8), %ymm3   # load B[k, j..j+3]

    # FMA: sum_vec += A[i,k] * B[k, j:j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm1

    incq    %r8
    cmpq    %rcx, %r8
    jl      .L_inner_vec_loop

.L_store_vec:
    # Store result to B[i, j:j+3]
    vmovupd %ymm1, (%rdi, %rdx, 8)

    addq    $4, %rdx            # j += 4
    cmpq    %r12, %rdx
    jl      .L_vec_loop

.L_vec_done:
    # --- Scalar remainder for columns j = (n/4)*4 .. n-1 ---
    movq    %rdx, %r8           # %r8 = j (scalar index)
.L_scalar_loop:
    cmpq    %r12, %r8
    jge     .L_row_done

    # Load B[i, j]
    vmovsd  (%rdi, %r8, 8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1    # sum = alpha * B[i,j]

    # Inner loop k = 0 .. i-1
    testq   %rcx, %rcx
    jz      .L_store_scalar

    xorq    %r9, %r9            # k = 0
.L_inner_scalar_loop:
    vmovsd  (%rsi, %r9, 8), %xmm2       # A[i,k]
    # B[k, j] address: B + k * ldb_bytes + j * 8
    imulq   %r15, %r9, %r10     # %r10 = k * ldb_bytes
    addq    %r14, %r10          # %r10 = &B[k,0]
    vmovsd  (%r10, %r8, 8), %xmm3       # B[k,j]
    vfmadd231sd %xmm2, %xmm3, %xmm1     # sum += A[i,k] * B[k,j]

    incq    %r9
    cmpq    %rcx, %r9
    jl      .L_inner_scalar_loop

.L_store_scalar:
    vmovsd  %xmm1, (%rdi, %r8, 8)
    incq    %r8
    jmp     .L_scalar_loop

.L_row_done:
    # Advance to next row i+1
    addq    %rbp, %rsi          # A_row += lda_bytes (m*8)
    addq    %r15, %rdi          # B_row += ldb_bytes (n*8)
    incq    %rcx                # i++
    jmp     .L_outer_loop

.L_outer_done:
    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
