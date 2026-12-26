.section .text
.globl gemm
.type gemm, @function
.align 16
gemm:
    # System V AMD64 ABI:
    # Integer/Pointer args: RDI, RSI, RDX, RCX, R8, R9
    # FP args: XMM0, XMM1, ...
    # RDI = ni, RSI = nj, RDX = nk
    # XMM0 = alpha, XMM1 = beta
    # R9 = C, [RSP+8] = A, [RSP+16] = B (after return address push)

    # Save callee-saved registers (RBX, RBP, R12-R15)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (A and B)
    # Stack layout after 6 pushes (48 bytes) + return addr (8 bytes):
    # RSP points to saved RBX.
    # Return address at 48(%rsp)
    # Arg 7 (A) at 56(%rsp)
    # Arg 8 (B) at 64(%rsp)
    movq    56(%rsp), %rbx     # rbx = A
    movq    64(%rsp), %rbp     # rbp = B

    # Move integer args to callee-saved registers
    movq    %rdi, %r12         # r12 = ni
    movq    %rsi, %r13         # r13 = nj
    movq    %rdx, %r14         # r14 = nk
    movq    %r9, %r15          # r15 = C

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm4  # ymm4 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm5  # ymm5 = beta (broadcast)

    # Precompute row strides in bytes
    # lda = nk * 8, ldb = nj * 8, ldc = nj * 8
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, %r8          # r8 = lda_bytes (A row stride)

    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r9          # r9 = ldb_bytes = ldc_bytes (B/C row stride)

    # Main computation loops:
    # r10 = i (row index), r11 = ni counter
    xorq    %r10, %r10
    movq    %r12, %r11

.loop_i:
    # Calculate C_row = r15 + i * r9
    movq    %r15, %rsi
    imulq   %r9, %r10, %rax
    addq    %rax, %rsi         # rsi = C_row

    # Calculate A_row = rbx + i * r8
    movq    %rbx, %rdi
    imulq   %r8, %r10, %rax
    addq    %rax, %rdi         # rdi = A_row

    # Process columns in chunks of 4 (one YMM vector = 4 doubles)
    movq    %r13, %rcx
    shrq    $2, %rcx           # rcx = nj / 4 (number of chunks)
    testq   %rcx, %rcx
    jz      .remainder_cols

    xorq    %rax, %rax         # rax = j_chunk index

.loop_j_chunk:
    # Calculate pointer to C[i, j_chunk*4]
    # Offset = j_chunk * 4 * 8 = j_chunk * 32
    movq    %rax, %rdx
    salq    $5, %rdx           # rdx = j_chunk * 32
    leaq    (%rsi, %rdx), %rdx # rdx = C_chunk_ptr

    # Load C and multiply by beta
    vmovapd (%rdx), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0    # ymm0 = beta * C

    # K-loop
    pushq   %rcx               # Save chunk count
    movq    %r14, %rcx         # rcx = nk counter
    xorq    %rdx, %rdx         # rdx = k index

    # Initialize B_row_ptr for k=0: B + j_chunk*32
    leaq    (%rbp, %rdx), %r11 # r11 = B_row_ptr (k=0), rdx is 0 here. Need j_chunk offset.
    # rdx was j_chunk*32, but clobbered by xor. Recalculate or save.
    # Save j_chunk*32 in r11 initially.
    movq    %rax, %r11
    salq    $5, %r11           # r11 = j_chunk * 32
    leaq    (%rbp, %r11), %r11 # r11 = B_row_ptr (k=0)

.loop_k:
    # Load A[i, k] (scalar) and broadcast
    vmovsd  (%rdi, %rdx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1      # ymm1 = A_ik

    # Multiply by alpha
    vmulpd  %ymm4, %ymm1, %ymm1    # ymm1 = alpha * A_ik

    # Load B[k, j_chunk*4] (4 doubles)
    vmovapd (%r11), %ymm2          # ymm2 = B_kj

    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    # Next k
    addq    $1, %rdx
    addq    %r9, %r11              # r11 += ldb_bytes (B row stride)
    decq    %rcx
    jnz     .loop_k

    # Store result to C_chunk_ptr (saved in rdx before k-loop? No, rdx used for k).
    # Recalculate C_chunk_ptr = rsi + rax*32
    movq    %rax, %rdx
    salq    $5, %rdx
    vmovapd %ymm0, (%rsi, %rdx)

    # Next chunk
    popq    %rcx                   # Restore chunk count
    addq    $1, %rax
    decq    %rcx
    jnz     .loop_j_chunk

.remainder_cols:
    # Handle remaining 1, 2, or 3 columns
    movq    %r13, %rax
    andq    $3, %rax               # rax = nj % 4
    testq   %rax, %rax
    jz      .next_row

    # Scalar remainder loop
    # rsi = C_row, rdi = A_row, rbp = B base
    # rcx = remainder count (1..3)
    movq    %rax, %rcx
    # Base column index = (nj/4)*4
    movq    %r13, %rax
    shrq    $2, %rax
    salq    $2, %rax               # rax = base_col

    # Loop over remainder columns
    xorq    %rdx, %rdx             # rdx = column offset (0, 1, 2)

.remainder_loop:
    # C_ptr = rsi + (rax + rdx) * 8
    leaq    (%rsi, %rax, 8), %r8
    leaq    (%r8, %rdx, 8), %r8    # r8 = C[i, col]

    # Load C, multiply by beta (xmm5 holds beta)
    vmovsd  (%r8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0    # xmm0 = beta * C

    # K-loop scalar
    movq    %r14, %r11             # r11 = nk counter
    xorq    %r9, %r9               # r9 = k index

.scalar_k_loop:
    # Load A[i, k]
    vmovsd  (%rdi, %r9, 8), %xmm1
    # Multiply by alpha (xmm4 holds alpha)
    vmulsd  %xmm4, %xmm1, %xmm1    # xmm1 = alpha * A_ik

    # Load B[k, col]
    # B_ptr = rbp + k*ldb_bytes + col*8
    # ldb_bytes in r9 register? No, r9 is k index. ldb_bytes in r9 globally (register r9).
    # Conflict: r9 used for k index. ldb_bytes is in register r9.
    # Use different register for k index (e.g., r10? r10=i. r11=nk counter).
    # r11 is nk counter. Use rcx? rcx=remainder count.
    # Register allocation fix: use r9 for ldb_bytes (global), use r11 for k index.
    # But r11 used for nk counter. Dec counter in loop.
    # Let's use memory for nk counter or swap.
    # r11 = nk counter. k index = (initial_nk - r11). Or just use a register for k.
    # Available: rax, rdx, rcx, r8, r9, r10, r11.
    # r9 = ldb_bytes (global). Keep it.
    # Use r10 for k index? r10 = i. Save i? i is in r10.
    # Use stack for k index.
    # Simpler: compute B_ptr incrementally.
    # Before k-loop: B_col_ptr = rbp + rax*8 + rdx*8 (k=0)
    # In loop: add ldb_bytes (r9) each iteration.

    # Re-write scalar k-loop with incremental pointer:
    # (Move this setup before loop)
    # leaq (%rbp, %rax, 8), %r11  # B + base_col*8
    # leaq (%r11, %rdx, 8), %r11  # B + col*8 (k=0)
    # movq %r14, %rcx             # nk counter
    # vmovsd %xmm5, %xmm2         # xmm2 = beta*C accumulator (xmm0)
    # loop...

    # Fixing register usage for scalar loop:
    # r8 = C_ptr
    # r9 = ldb_bytes (stride)
    # r10 = i
    # r11 = free
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = C
    # rbx = A
    # rbp = B
    # rsi = C_row
    # rdi = A_row
    # rax = base_col
    # rdx = col_offset
    # rcx = rem_count

    # Setup incremental B pointer for this column
    leaq    (%rbp, %rax, 8), %r11
    leaq    (%r11, %rdx, 8), %r11   # r11 = B[k=0, col]
    movq    %r14, %r14              # nk counter in r14 (already there)

.scalar_k_loop2:
    # Load A_ik
    vmovsd  (%rdi, %r9, 8), %xmm1   # r9 is k index? No, r9 is ldb_bytes.
    # Need k index. Use a new register. r10 is i. r11 is B_ptr. r12-r15 callee saved.
    # Use rcx for k index? rcx is rem_count (outer loop).
    # Use stack slot for k index.
    # Or use r9 for k index, save ldb_bytes elsewhere.
    # ldb_bytes is constant. Keep in r9. Use %r8 for k index? r8=C_ptr.
    # Use %rax for k index? rax=base_col.
    # Use %rdx for k index? rdx=col_offset.
    # Use %rcx for k index, save rem_count on stack.
    pushq   %rcx                    # Save rem_count
    xorq    %rcx, %rcx              # rcx = k index
    movq    %r14, %r8               # r8 = nk limit (r14=nk)

.scalar_k_loop3:
    vmovsd  (%rdi, %rcx, 8), %xmm1  # A_ik
    vmulsd  %xmm4, %xmm1, %xmm1     # alpha * A_ik
    vmovsd  (%r11), %xmm2           # B_kj
    mulsd   %xmm2, %xmm1            # (alpha*A_ik) * B_kj
    addsd   %xmm1, %xmm0            # Accumulate
    addq    $1, %rcx
    addq    %r9, %r11               # B_ptr += ldb_bytes
    cmpq    %r8, %rcx
    jne     .scalar_k_loop3
    popq    %rcx                    # Restore rem_count

    # Store result
    vmovsd  %xmm0, (%r8)            # r8 = C_ptr

    # Next remainder column
    addq    $1, %rdx
    decq    %rcx
    jnz     .remainder_loop

.next_row:
    incq    %r10
    decq    %r11
    jnz     .loop_i

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
