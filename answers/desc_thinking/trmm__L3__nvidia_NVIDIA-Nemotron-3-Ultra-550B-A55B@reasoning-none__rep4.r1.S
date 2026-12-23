.text
.global trmm
.align 16
trmm:
    # System V AMD64 ABI:
    # RDI = m (rows of A, rows of B)
    # RSI = n (cols of B)
    # XMM0 = alpha (double)
    # RCX = A (const double *)
    # R8  = B (double *)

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

    # n4 = n / 4 (number of 4-col chunks/vectors)
    movq    %r14, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx
    movq    %rax, %rbp        # rbp = n4 (loop count for full vectors)
    movq    %rdx, %r11        # r11 = n_rem (remaining columns 0..3)

    # Precompute A_row_stride = m * 8
    movq    %r13, %rax
    salq    $3, %rax
    movq    %rax, %r10        # r10 = A_row_stride = m*8

    # Precompute B_row_stride = n * 8
    movq    %r14, %rax
    salq    $3, %rax
    movq    %rax, %r9         # r9 = B_row_stride = n*8

    # Outer loop over i = 0 .. m-1
    xorq    %rdi, %rdi        # i = 0
.L_i_loop:
    cmpq    %r13, %rdi
    jge     .L_i_loop_end

    # Middle loop over column chunks (j_vec_base = 0, 4, 8, ... vectors)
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
    # Initialize accumulators from B[i, j_base*4]
    # B[i] base pointer: r15 + i * r9
    movq    %r9, %rbx
    imulq   %rdi, %rbx        # rbx = i * B_row_stride
    addq    %r15, %rbx        # rbx = &B[i,0]
    # Byte offset for j_base vectors: j_base * 32
    movq    %rsi, %rax
    salq    $5, %rax          # rax = j_base * 32
    leaq    (%rbx,%rax), %rbx # rbx = &B[i, j_base*4]

    # Load accumulators
    cmpq    $1, %rcx
    je      .L_load_1
    cmpq    $2, %rcx
    je      .L_load_2
    cmpq    $3, %rcx
    je      .L_load_3
    # rcx == 4
    vmovupd (%rbx), %ymm1
    vmovupd 32(%rbx), %ymm2
    vmovupd 64(%rbx), %ymm3
    vmovupd 96(%rbx), %ymm4
    jmp     .L_load_done
.L_load_3:
    vmovupd (%rbx), %ymm1
    vmovupd 32(%rbx), %ymm2
    vmovupd 64(%rbx), %ymm3
    jmp     .L_load_done
.L_load_2:
    vmovupd (%rbx), %ymm1
    vmovupd 32(%rbx), %ymm2
    jmp     .L_load_done
.L_load_1:
    vmovupd (%rbx), %ymm1
.L_load_done:

    # Inner loop over k = i+1 to m-1
    leaq    1(%rdi), %rdx     # k = i+1
    cmpq    %r13, %rdx
    jge     .L_k_loop_end     # if i+1 >= m, skip

    # Precompute A column i base address: A[k,i] = r12 + k*r10 + i*8
    movq    %rdi, %rax
    salq    $3, %rax          # i*8
    addq    %r12, %rax        # rax = &A[0, i]
    movq    %rax, %r8         # r8 = base of column i in A.

.L_k_loop:
    # Load A[k, i]
    movq    %r10, %rax
    imulq   %rdx, %rax        # k * A_row_stride
    addq    %r8, %rax         # &A[k,i]
    vmovsd  (%rax), %xmm5     # load scalar A[k,i]
    vbroadcastsd %xmm5, %ymm5

    # Load B[k, j_base*4 .. ] into temps
    # B[k] base: r15 + k * r9
    movq    %r9, %rax
    imulq   %rdx, %rax        # k * B_row_stride
    addq    %r15, %rax        # &B[k,0]
    addq    %rsi, %rax        # rsi is vec index, need *32
    movq    %rsi, %rbx
    salq    $5, %rbx          # j_base * 32
    addq    %rax, %rbx        # rbx = &B[k, j_base*4]

    # Load based on rcx and FMADD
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
    # Recompute address: &B[i,0] + j_base*32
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
    testq   %r11, %r11
    jz      .L_i_next

    # Process remainder columns for row i
    # Base pointer for B[i]: r15 + i*r9
    movq    %r9, %rax
    imulq   %rdi, %rax
    addq    %r15, %rax        # rax = &B[i,0]
    # Remainder starts at column n4*4
    movq    %rbp, %rbx        # n4
    salq    $2, %rbx          # n4*4 (columns)
    salq    $3, %rbx          # *8 bytes
    addq    %rax, %rbx        # rbx = &B[i, n4*4]

    # Load initial values into xmm1, xmm2, xmm3
    movq    $0, %rcx          # rem index
.L_rem_init:
    cmpq    %r11, %rcx
    jge     .L_rem_init_done
    vmovsd  (%rbx,%rcx,8), %xmm1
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

.L_rem_k_loop:
    # Load A[k,i]
    movq    %r10, %rax
    imulq   %rdx, %rax
    addq    %r8, %rax
    vmovsd  (%rax), %xmm5     # A[k,i]

    # Load B[k, rem_cols]
    movq    %r9, %rax
    imulq   %rdx, %rax
    addq    %r15, %rax        # &B[k,0]
    # rem_start*8 = n4*32
    movq    %rbp, %rcx
    salq    $5, %rcx          # n4*32
    addq    %rax, %rcx        # rcx = &B[k, rem_start]

    movq    $0, %rax          # rem index
.L_rem_k_inner:
    cmpq    %r11, %rax
    jge     .L_rem_k_inner_done
    vmovsd  (%rcx,%rax,8), %xmm6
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
