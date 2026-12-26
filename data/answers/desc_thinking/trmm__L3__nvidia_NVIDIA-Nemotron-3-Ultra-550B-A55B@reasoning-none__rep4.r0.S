.text
.global trmm
.align 16
trmm:
    # System V AMD64 ABI: arguments in RDI, RSI, RDX, RCX, R8, R9
    # RDI = m (rows of A, rows of B)
    # RSI = n (cols of B)
    # RDX = alpha (passed as double in XMM0? Wait, integer args first.)
    # Actually: integer/pointer args: RDI, RSI, RDX, RCX, R8, R9.
    # Floating point args: XMM0-XMM7.
    # Here: m (int), n (int), alpha (double), A (ptr), B (ptr).
    # So: RDI=m, RSI=n, XMM0=alpha, RCX=A, R8=B.

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        # r13 = m
    movq    %rsi, %r14        # r14 = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r15        # r15 = B
    # alpha in xmm0

    # Broadcast alpha to ymm0 (4 doubles)
    vbroadcastsd %xmm0, %ymm0

    # n4 = n / 4 (number of 4-col chunks)
    movq    %r14, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx
    movq    %rax, %rbp        # rbp = n4 (loop count for full vectors)
    movq    %rdx, %r11        # r11 = n_rem (remaining columns 0..3)

    # Precompute A_row_stride = m * 8
    leaq    (%r13,%r13,2), %rax   # m*3
    leaq    (%rax,%rax,2), %rax   # m*12? No, better: m*8
    # Actually: m*8 = m<<3
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r10        # r10 = A_row_stride = m*8

    # Precompute B_row_stride = n * 8
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, %r9         # r9 = B_row_stride = n*8

    # Outer loop over i = 0 .. m-1
    xorq    %rdi, %rdi        # i = 0
.L_outer_loop:
    # Address of B[i, 0] = r15 + i * n * 8
    movq    %r15, %rax
    addq    %rdi, %rax        # rdi = i * B_row_stride? No, rdi is index i. We need i * B_row_stride.
    # Better: maintain pointers.
    # Let's keep rdi as i (index). Compute pointers inside.
    # But we have B_row_stride in r9.
    leaq    (%r15, %rdi, 8), %rbx   # rbx = &B[i]? No, rdi is index, not offset.
    # rdi is index i. Offset = i * B_row_stride.
    # Let's use rsi as running pointer for B row? Or compute.
    # Since we have n4 loop, we can increment pointers.
    # Let's set up pointers for current row i of B.
    # B_row_i = r15 + i * r9
    movq    %r9, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax
    movq    %rax, %rbx        # rbx = B_row_i (pointer to B[i,0])

    # Load current row of B into vector registers (ymm1..ymm4 for 4 vectors? No, n4 can be large).
    # We need to accumulate B'[i] = alpha * sum_{k=i}^{m-1} A[k,i] * B[k]
    # So we iterate k from i to m-1.
    # For each k, we load B[k] (n elements) and scale by A[k,i] and alpha, add to accumulator for row i.
    # Wait: Operation is B := alpha * A^T * B.
    # A is m x m unit lower triangular. A^T is unit upper triangular.
    # (A^T * B)[i, j] = sum_{k=0}^{m-1} A^T[i, k] * B[k, j] = sum_{k=i}^{m-1} A[k, i] * B[k, j] (since A^T[i,k] = A[k,i], and A[k,i]=0 for k<i, A[i,i]=1).
    # So B'[i, j] = alpha * ( B[i, j] + sum_{k=i+1}^{m-1} A[k, i] * B[k, j] ).
    # This is a standard TRMM (triangular matrix-matrix multiply).
    # We are computing row i of result.

    # Algorithm for row i:
    # 1. Load B[i] into accumulators (vectors).
    # 2. For k = i+1 to m-1:
    #    a. Load A[k, i] (scalar).
    #    b. Load B[k] (vectors).
    #    c. accum += A[k,i] * B[k]
    # 3. accum *= alpha
    # 4. Store accum to B[i].

    # We'll use ymm1..ymm4 for 4 accumulators (processing 4 vectors = 16 doubles at a time? No, ymm holds 4 doubles).
    # Let's process 4 columns per vector (AVX 256-bit = 4 doubles).
    # We need n4 vectors per row.
    # If n4 is large, we must spill accumulators to stack or loop over chunks of columns.
    # Since m and n are arbitrary, we should loop over column chunks that fit in registers.
    # Available vector regs: ymm0..ymm15. ymm0 = alpha. ymm1-ymm15 = 14 regs for accumulators.
    # 14 vectors * 4 doubles = 56 doubles per inner loop iteration.
    # Let's process columns in chunks of 56 (14 vectors).
    # But code complexity increases. Simpler: loop over j (column chunks) in outer loop? No, standard is row-wise.
    # Better: For each row i, loop over column chunks (e.g., 4 vectors at a time) to keep register pressure low.
    # Or just loop over n4 vectors one by one? That would reload A[k,i] many times.
    # Best: Load a block of B[k] rows into registers? No, B is large.
    # Standard approach: Loop over k (rows) in inner loop, and for each k, loop over column chunks of B[k] to update accumulators for row i.
    # But accumulators for row i must be held across k-loop.
    # So we need to hold accumulators for current row i for a chunk of columns.
    # Let's choose chunk size = 4 vectors (16 doubles) -> 4 ymm registers.
    # Then we loop over column chunks for row i.
    # Outer loop: i = 0..m-1
    #   Middle loop: j_chunk = 0 .. n4-1 step 4 (or 8, etc.)
    #     Load B[i, j_chunk..] into ymm1..ymm4 (accumulators)
    #     Inner loop: k = i+1 .. m-1
    #       Load A[k,i]
    #       Load B[k, j_chunk..] into ymm5..ymm8
    #       acc += A[k,i] * B[k]
    #     acc *= alpha
    #     Store acc to B[i, j_chunk..]
    # This is good. Register usage: 4 acc + 4 temp + alpha = 9 ymm. Plenty left.

    # Let's implement with chunk size of 4 vectors (16 columns).
    # n4 = total vectors (n/4).
    # We'll loop j_vec from 0 to n4-1, step 4.
    # But we also have remainder.

    # Let's restructure registers:
    # r13 = m
    # r14 = n
    # r12 = A
    # r15 = B
    # r10 = A_row_stride (m*8)
    # r9  = B_row_stride (n*8)
    # rbp = n4 (total vectors)
    # r11 = n_rem

    # Outer loop i
    xorq    %rdi, %rdi        # i = 0
.L_i_loop:
    cmpq    %r13, %rdi
    jge     .L_i_loop_end

    # Middle loop over column chunks (j_base = 0, 4, 8, ... vectors)
    xorq    %rsi, %rsi        # j_vec_base = 0 (in vectors, each vec = 4 cols)

.L_j_chunk_loop:
    cmpq    %rbp, %rsi
    jge     .L_j_chunk_done

    # Compute number of vectors in this chunk (up to 4)
    movq    %rbp, %rax
    subq    %rsi, %rax        # remaining vectors
    cmpq    $4, %rax
    jge     .L_chunk_full
    # Remainder chunk (1,2,3 vectors)
    movq    %rax, %rcx        # rcx = num_vecs_in_chunk (1..3)
    jmp     .L_chunk_size_set
.L_chunk_full:
    movq    $4, %rcx          # rcx = 4
.L_chunk_size_set:
    # rcx = number of vectors to process in this chunk (1..4)
    # We'll use ymm1, ymm2, ymm3, ymm4 for accumulators.
    # Initialize accumulators from B[i, j_base*4]
    # B[i] base pointer: r15 + i * r9
    # Offset for j_base: j_base * 32 (bytes per vector)
    movq    %r9, %rax
    imulq   %rdi, %rax        # i * B_row_stride
    addq    %r15, %rax        # base of B[i]
    addq    %rsi, %rax        # j_base in vectors? No, rsi is vector index. Byte offset = rsi * 32.
    leaq    (%rax,%rsi,5), %rax # rsi*32 = rsi*32. lea (rax, rsi, 5) -> rax + rsi*4? No.
    # 32 = 2^5. salq $5, %rsi? But we need rsi later.
    movq    %rsi, %rax
    salq    $5, %rax          # rax = j_base * 32
    addq    %r15, %rax        # B base
    addq    %rdi, %rax        # Wait, i * B_row_stride not added.
    # Let's do properly:
    movq    %r9, %rax         # B_row_stride
    imulq   %rdi, %rax        # i * stride
    addq    %r15, %rax        # &B[i,0]
    addq    %rsi, %rax        # No, rsi is vec index.
    # Better: keep a pointer for B[i, j_base*4]
    movq    %r9, %rbx
    imulq   %rdi, %rbx        # rbx = i * B_row_stride
    addq    %r15, %rbx        # rbx = &B[i,0]
    movq    %rsi, %rax
    salq    $5, %rax          # rax = j_base * 32
    addq    %rbx, %rax        # rax = &B[i, j_base*4]

    # Load accumulators
    # We'll load based on rcx (1..4)
    # Use a jump table or conditional loads.
    # Since max 4, we can do:
    cmpq    $1, %rcx
    je      .L_load_1
    cmpq    $2, %rcx
    je      .L_load_2
    cmpq    $3, %rcx
    je      .L_load_3
    # rcx == 4
    vmovupd (%rax), %ymm1
    vmovupd 32(%rax), %ymm2
    vmovupd 64(%rax), %ymm3
    vmovupd 96(%rax), %ymm4
    jmp     .L_load_done
.L_load_3:
    vmovupd (%rax), %ymm1
    vmovupd 32(%rax), %ymm2
    vmovupd 64(%rax), %ymm3
    jmp     .L_load_done
.L_load_2:
    vmovupd (%rax), %ymm1
    vmovupd 32(%rax), %ymm2
    jmp     .L_load_done
.L_load_1:
    vmovupd (%rax), %ymm1
.L_load_done:

    # Inner loop over k = i+1 to m-1
    leaq    1(%rdi), %rdx     # k = i+1
    cmpq    %r13, %rdx
    jge     .L_k_loop_end     # if i+1 >= m, skip

    # Precompute A column i base address for k-loop: A[k,i] is at A + k*m*8 + i*8
    # A_col_i_base = r12 + i*8
    movq    %r12, %rax
    leaq    (%rax,%rdi,8), %rax   # rax = &A[i,i] (but we need &A[k,i] for k>i)
    # Actually A[k,i] = A + k * r10 + i * 8
    # Let's keep A_col_i_base = r12 + i*8 in a register.
    leaq    (%r12,%rdi,8), %r8    # r8 = &A[0,i]? No, r12 is base. r12 + i*8 = &A[0,i]? Row-major: A[row, col] = base + row*m*8 + col*8.
    # So A[k,i] = r12 + k*r10 + i*8.
    # Base for column i: r12 + i*8. Then add k*r10.
    movq    %r12, %rax
    addq    %rdi, %rax        # i*8? No, i*8 bytes.
    leaq    (%rax,%rdi,8), %rax # Wrong.
    # rdi is i. i*8 = rdi<<3.
    movq    %rdi, %rax
    salq    $3, %rax
    addq    %r12, %rax        # rax = &A[0, i] (first row, column i)
    movq    %rax, %r8         # r8 = base of column i in A.

.L_k_loop:
    # Load A[k, i]
    # Address = r8 + k * r10
    movq    %r10, %rax
    imulq   %rdx, %rax        # k * A_row_stride
    addq    %r8, %rax         # &A[k,i]
    vmovsd  (%rax), %xmm5     # load scalar A[k,i]
    # Broadcast to ymm5
    vbroadcastsd %xmm5, %ymm5

    # Load B[k, j_base*4 .. ] into ymm6, ymm7, ymm8, ymm9 (temps)
    # B[k] base: r15 + k * r9
    movq    %r9, %rax
    imulq   %rdx, %rax        # k * B_row_stride
    addq    %r15, %rax        # &B[k,0]
    addq    %rsi, %rax        # j_base offset? rsi is vec index.
    movq    %rsi, %rbx
    salq    $5, %rbx          # j_base * 32
    addq    %rax, %rbx        # rbx = &B[k, j_base*4]

    # Load based on rcx
    cmpq    $4, %rcx
    je      .L_k_load_4
    cmpq    $3, %rcx
    je      .L_k_load_3
    cmpq    $2, %rcx
    je      .L_k_load_2
    # 1
    vmovupd (%rbx), %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm1
    jmp     .L_k_loop_next
.L_k_load_2:
    vmovupd (%rbx), %ymm6
    vmovupd 32(%rbx), %ymm7
    vfmadd231pd %ymm5, %ymm6, %ymm1
    vfmadd231pd %ymm5, %ymm7, %ymm2
    jmp     .L_k_loop_next
.L_k_load_3:
    vmovupd (%rbx), %ymm6
    vmovupd 32(%rbx), %ymm7
    vmovupd 64(%rbx), %ymm8
    vfmadd231pd %ymm5, %ymm6, %ymm1
    vfmadd231pd %ymm5, %ymm7, %ymm2
    vfmadd231pd %ymm5, %ymm8, %ymm3
    jmp     .L_k_loop_next
.L_k_load_4:
    vmovupd (%rbx), %ymm6
    vmovupd 32(%rbx), %ymm7
    vmovupd 64(%rbx), %ymm8
    vmovupd 96(%rbx), %ymm9
    vfmadd231pd %ymm5, %ymm6, %ymm1
    vfmadd231pd %ymm5, %ymm7, %ymm2
    vfmadd231pd %ymm5, %ymm8, %ymm3
    vfmadd231pd %ymm5, %ymm9, %ymm4

.L_k_loop_next:
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L_k_loop

.L_k_loop_end:
    # Multiply accumulators by alpha (ymm0)
    cmpq    $4, %rcx
    je      .L_scale_4
    cmpq    $3, %rcx
    je      .L_scale_3
    cmpq    $2, %rcx
    je      .L_scale_2
    vmulpd  %ymm0, %ymm1, %ymm1
    jmp     .L_scale_done
.L_scale_2:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    jmp     .L_scale_done
.L_scale_3:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    jmp     .L_scale_done
.L_scale_4:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
.L_scale_done:

    # Store accumulators back to B[i, j_base*4]
    # Address same as load: rbx = &B[i, j_base*4] (we computed earlier in rax, but rbx was used for B[k]).
    # Recompute: &B[i,0] + j_base*32
    movq    %r9, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax
    movq    %rsi, %rbx
    salq    $5, %rbx
    addq    %rax, %rbx        # rbx = &B[i, j_base*4]

    cmpq    $4, %rcx
    je      .L_store_4
    cmpq    $3, %rcx
    je      .L_store_3
    cmpq    $2, %rcx
    je      .L_store_2
    vmovupd %ymm1, (%rbx)
    jmp     .L_store_done
.L_store_2:
    vmovupd %ymm1, (%rbx)
    vmovupd %ymm2, 32(%rbx)
    jmp     .L_store_done
.L_store_3:
    vmovupd %ymm1, (%rbx)
    vmovupd %ymm2, 32(%rbx)
    vmovupd %ymm3, 64(%rbx)
    jmp     .L_store_done
.L_store_4:
    vmovupd %ymm1, (%rbx)
    vmovupd %ymm2, 32(%rbx)
    vmovupd %ymm3, 64(%rbx)
    vmovupd %ymm4, 96(%rbx)
.L_store_done:

    # Next column chunk
    addq    $4, %rsi
    jmp     .L_j_chunk_loop

.L_j_chunk_done:
    # Handle remainder columns (n_rem = 1,2,3 columns)
    # n_rem in r11 (0..3)
    testq   %r11, %r11
    jz      .L_i_next

    # Process remainder columns for row i
    # We can do scalar or masked vector. Since only 1-3 cols, scalar is fine.
    # B[i, j] for j = n4*4 .. n-1
    # Accumulate in xmm registers.
    # Base pointer for B[i]: r15 + i*r9
    movq    %r9, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax        # rax = &B[i,0]
    # Remainder starts at column n4*4
    movq    %rbp, %rbx        # n4
    salq    $2, %rbx          # n4*4 (columns)
    salq    $3, %rbx          # *8 bytes
    addq    %rax, %rbx        # rbx = &B[i, n4*4]

    # Load initial values
    movq    $0, %rcx          # rem index
.L_rem_init:
    cmpq    %r11, %rcx
    jge     .L_rem_init_done
    vmovsd  (%rbx,%rcx,8), %xmm1
    # store in xmm1, xmm2, xmm3? Use stack or regs.
    # Since max 3, use xmm1, xmm2, xmm3.
    cmpq    $0, %rcx
    je      .L_rem_init_0
    cmpq    $1, %rcx
    je      .L_rem_init_1
    # 2
    vmovsd  (%rbx,%rcx,8), %xmm3
    jmp     .L_rem_init_next
.L_rem_init_1:
    vmovsd  (%rbx,%rcx,8), %xmm2
    jmp     .L_rem_init_next
.L_rem_init_0:
    vmovsd  (%rbx,%rcx,8), %xmm1
.L_rem_init_next:
    incq    %rcx
    jmp     .L_rem_init
.L_rem_init_done:

    # Inner loop k = i+1 .. m-1
    leaq    1(%rdi), %rdx
    cmpq    %r13, %rdx
    jge     .L_rem_k_done

    # A column i base in r8 (already set)
.L_rem_k_loop:
    # Load A[k,i]
    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %r8, %rax
    vmovsd  (%rax), %xmm5     # A[k,i]

    # Load B[k, rem_cols]
    movq    %r9, %rax
    imulq   %rdx, %rax
    addq    %r15, %rax
    addq    %rbx, %rax        # wait, rbx is &B[i, rem_start]. For B[k], it's &B[k,0] + rem_start*8.
    # Actually rbx = &B[i, rem_start]. So &B[k, rem_start] = r15 + k*r9 + rem_start*8.
    # We have rax = &B[k,0]. rem_start*8 = (n4*4)*8 = n4*32 = rbp*32.
    movq    %rbp, %rcx
    salq    $5, %rcx          # n4*32
    addq    %rax, %rcx        # rcx = &B[k, rem_start]

    movq    $0, %rax          # rem index
.L_rem_k_inner:
    cmpq    %r11, %rax
    jge     .L_rem_k_inner_done
    vmovsd  (%rcx,%rax,8), %xmm6
    # fmadd: acc = acc + A[k,i] * B[k,j]
    cmpq    $0, %rax
    je      .L_rem_fmadd_0
    cmpq    $1, %rax
    je      .L_rem_fmadd_1
    # 2
    vfmadd231sd %xmm5, %xmm6, %xmm3
    jmp     .L_rem_fmadd_next
.L_rem_fmadd_1:
    vfmadd231sd %xmm5, %xmm6, %xmm2
    jmp     .L_rem_fmadd_next
.L_rem_fmadd_0:
    vfmadd231sd %xmm5, %xmm6, %xmm1
.L_rem_fmadd_next:
    incq    %rax
    jmp     .L_rem_k_inner
.L_rem_k_inner_done:
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L_rem_k_loop

.L_rem_k_done:
    # Scale by alpha
    vmulsd  %xmm0, %xmm1, %xmm1
    cmpq    $1, %r11
    jle     .L_rem_scale_done
    vmulsd  %xmm0, %xmm2, %xmm2
    cmpq    $2, %r11
    jle     .L_rem_scale_done
    vmulsd  %xmm0, %xmm3, %xmm3
.L_rem_scale_done:

    # Store back
    movq    $0, %rax
.L_rem_store:
    cmpq    %r11, %rax
    jge     .L_rem_store_done
    cmpq    $0, %rax
    je      .L_rem_store_0
    cmpq    $1, %rax
    je      .L_rem_store_1
    vmovsd  %xmm3, (%rbx,%rax,8)
    jmp     .L_rem_store_next
.L_rem_store_1:
    vmovsd  %xmm2, (%rbx,%rax,8)
    jmp     .L_rem_store_next
.L_rem_store_0:
    vmovsd  %xmm1, (%rbx,%rax,8)
.L_rem_store_next:
    incq    %rax
    jmp     .L_rem_store
.L_rem_store_done:

.L_i_next:
    incq    %rdi
    jmp     .L_i_loop

.L_i_loop_end:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
