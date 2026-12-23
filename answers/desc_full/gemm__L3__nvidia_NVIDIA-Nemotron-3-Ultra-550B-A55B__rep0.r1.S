.section .text
.globl gemm
.type gemm, @function
gemm:
    # ---------------------------------------------------------
    # Prologue: Save callee-saved registers
    # ---------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15
    pushq   %r13            # 6 pushes = 48 bytes, stack 16-byte aligned

    # ---------------------------------------------------------
    # Argument Assignment (System V AMD64 ABI)
    # RDI: ni (M), RSI: nj (N), RDX: nk (K)
    # XMM0: alpha, XMM1: beta
    # RCX: C, R8: A, R9: B
    # ---------------------------------------------------------
    movq    %rdi, %r12      # r12 = M (ni)
    movq    %rsi, %r13      # r13 = N (nj)
    movq    %rdx, %r14      # r14 = K (nk)
    movq    %rcx, %r15      # r15 = C base pointer
    movq    %r8,  %rbx      # rbx = A base pointer
    movq    %r9,  %rbp      # rbp = B base pointer

    # ---------------------------------------------------------
    # Broadcast Alpha and Beta to YMM registers
    # ---------------------------------------------------------
    vbroadcastsd  %xmm0, %ymm14     # ymm14 = alpha (broadcast)
    vbroadcastsd  %xmm1, %ymm15     # ymm15 = beta  (broadcast)

    # ---------------------------------------------------------
    # Precompute Strides (in bytes)
    # LDA = K * 8, LDB = N * 8, LDC = N * 8
    # ---------------------------------------------------------
    movq    %r14, %rdi              # K
    salq    $3, %rdi                # rdi = LDA_bytes = K * 8
    movq    %r13, %rsi              # N
    salq    $3, %rsi                # rsi = LDC_bytes = LDB_bytes = N * 8

    # ---------------------------------------------------------
    # Main Loop: 4x8 Microkernel (MR=4, NR=8)
    # Iterates i_tile = 0 .. M_main-1 step 4
    #          j_tile = 0 .. N_main-1 step 8
    # M_main = M & ~3, N_main = N & ~7
    # ---------------------------------------------------------
    xorq    %r8, %r8                # r8 = i_tile
.main_i_loop:
    movq    %r12, %rax
    andq    $-4, %rax               # M_main
    cmpq    %rax, %r8
    jge     .right_strip            # Exit if i_tile >= M_main

    xorq    %r9, %r9                # r9 = j_tile
.main_j_loop:
    movq    %r13, %rax
    andq    $-8, %rax               # N_main
    cmpq    %rax, %r9
    jge     .main_i_next            # Next i_tile

    # ---- Microkernel 4x8 Inline ----
    pushq   %r8                     # Save i_tile, j_tile
    pushq   %r9

    # Setup A pointers (rcx, rdx, rax, r8) for 4 rows
    movq    %rbx, %rcx              # A_base
    movq    8(%rsp), %rax           # i_tile
    imulq   %rdi, %rax              # i_tile * LDA_bytes
    addq    %rax, %rcx              # A_row0
    leaq    (%rcx, %rdi), %rdx      # A_row1
    leaq    (%rdx, %rdi), %rax      # A_row2
    leaq    (%rax, %rdi), %r8       # A_row3

    # Setup B pointer (r11) for current column tile
    movq    %rbp, %r11              # B_base
    movq    (%rsp), %r10            # j_tile
    salq    $3, %r10                # j_tile * 8
    addq    %r10, %r11              # B_row (k=0)

    # Setup C pointer (r9) for current tile
    movq    %r15, %r9               # C_base
    movq    8(%rsp), %r10           # i_tile
    imulq   %rsi, %r10              # i_tile * LDC_bytes
    addq    %r10, %r9
    movq    (%rsp), %r10            # j_tile
    salq    $3, %r10
    addq    %r10, %r9               # C_row0

    # Load C Tile (4x8) and Scale by Beta
    vmovupd (%r9), %ymm0
    vmovupd 32(%r9), %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1

    vmovupd (%r9, %rsi), %ymm2
    vmovupd 32(%r9, %rsi), %ymm3
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3

    vmovupd (%r9, %rsi, 2), %ymm4
    vmovupd 32(%r9, %rsi, 2), %ymm5
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5

    leaq    (%r9, %rsi, 2), %r10
    addq    %rsi, %r10              # C_row3 = C_row0 + 3*LDC
    vmovupd (%r10), %ymm6
    vmovupd 32(%r10), %ymm7
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7

    # K-Loop
    movq    %r14, %r10              # K counter
.k_loop_4x8:
    # Load A column (4 elements) and broadcast
    vmovsd  (%rcx), %xmm8
    vbroadcastsd %xmm8, %ymm8
    vmovsd  (%rdx), %xmm9
    vbroadcastsd %xmm9, %ymm9
    vmovsd  (%rax), %xmm10
    vbroadcastsd %xmm10, %ymm10
    vmovsd  (%r8), %xmm11
    vbroadcastsd %xmm11, %ymm11

    # Load B row (8 elements)
    vmovupd (%r11), %ymm12
    vmovupd 32(%r11), %ymm13

    # Scale B by Alpha
    vmulpd  %ymm14, %ymm12, %ymm12
    vmulpd  %ymm14, %ymm13, %ymm13

    # FMA: C += A * B
    vfmadd231pd %ymm12, %ymm8, %ymm0
    vfmadd231pd %ymm13, %ymm8, %ymm1
    vfmadd231pd %ymm12, %ymm9, %ymm2
    vfmadd231pd %ymm13, %ymm9, %ymm3
    vfmadd231pd %ymm12, %ymm10, %ymm4
    vfmadd231pd %ymm13, %ymm10, %ymm5
    vfmadd231pd %ymm12, %ymm11, %ymm6
    vfmadd231pd %ymm13, %ymm11, %ymm7

    # Advance pointers
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rax
    addq    $8, %r8
    addq    %rsi, %r11              # B_ptr += LDB_bytes

    decq    %r10
    jnz     .k_loop_4x8

    # Store C Tile
    vmovupd %ymm0, (%r9)
    vmovupd %ymm1, 32(%r9)
    vmovupd %ymm2, (%r9, %rsi)
    vmovupd %ymm3, 32(%r9, %rsi)
    vmovupd %ymm4, (%r9, %rsi, 2)
    vmovupd %ymm5, 32(%r9, %rsi, 2)
    leaq    (%r9, %rsi, 2), %r10
    addq    %rsi, %r10
    vmovupd %ymm6, (%r10)
    vmovupd %ymm7, 32(%r10)

    popq    %r9
    popq    %r8
    # ---- End Microkernel 4x8 ----

.main_j_next:
    addq    $8, %r9
    jmp     .main_j_loop

.main_i_next:
    addq    $4, %r8
    jmp     .main_i_loop

    # ---------------------------------------------------------
    # Right Strip: Full 4-row tiles, Remaining Columns (1-7)
    # Scalar Microkernel 4x1
    # ---------------------------------------------------------
.right_strip:
    xorq    %r8, %r8                # i_tile
.right_i_loop:
    movq    %r12, %rax
    andq    $-4, %rax
    cmpq    %rax, %r8
    jge     .bottom_strip

    movq    %r13, %rax
    andq    $-8, %rax
    movq    %rax, %r9               # j = N_main
.right_j_loop:
    cmpq    %r13, %r9
    jge     .right_i_next

    # ---- Microkernel 4x1 (Scalar) ----
    pushq   %r8
    pushq   %r9

    # A pointers
    movq    %rbx, %rcx
    movq    8(%rsp), %rax           # i_tile
    imulq   %rdi, %rax
    addq    %rax, %rcx
    leaq    (%rcx, %rdi), %rdx
    leaq    (%rdx, %rdi), %rax
    leaq    (%rax, %rdi), %r8

    # B pointer (column j)
    movq    %rbp, %r11
    movq    (%rsp), %r10            # j
    salq    $3, %r10
    addq    %r10, %r11

    # C pointers
    movq    %r15, %r9
    movq    8(%rsp), %r10           # i_tile
    imulq   %rsi, %r10
    addq    %r10, %r9
    movq    (%rsp), %r10            # j
    salq    $3, %r10
    addq    %r10, %r9

    # Load Beta * C for 4 rows
    vmovsd  (%r9), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%r9, %rsi), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  (%r9, %rsi, 2), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    leaq    (%r9, %rsi, 2), %r10
    addq    %rsi, %r10              # Row 3 address
    vmovsd  (%r10), %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3

    vmovsd  %xmm14, %xmm4           # Alpha

    movq    %r14, %r10              # K counter
.k_loop_4x1:
    vmovsd  (%r11), %xmm5           # B[k, j]
    mulsd   %xmm4, %xmm5            # Alpha * B

    vmovsd  (%rcx), %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm0
    vmovsd  (%rdx), %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm1
    vmovsd  (%rax), %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm2
    vmovsd  (%r8), %xmm6
    vfmadd231sd %xmm5, %xmm6, %xmm3

    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rax
    addq    $8, %r8
    addq    %rsi, %r11

    decq    %r10
    jnz     .k_loop_4x1

    # Store results
    vmovsd  %xmm0, (%r9)
    vmovsd  %xmm1, (%r9, %rsi)
    vmovsd  %xmm2, (%r9, %rsi, 2)
    leaq    (%r9, %rsi, 2), %r10
    addq    %rsi, %r10
    vmovsd  %xmm3, (%r10)

    popq    %r9
    popq    %r8
    # ---- End Microkernel 4x1 ----

.right_j_next:
    incq    %r9
    jmp     .right_j_loop

.right_i_next:
    addq    $4, %r8
    jmp     .right_i_loop

    # ---------------------------------------------------------
    # Bottom Strip: Remaining Rows (1-3), All Columns
    # Scalar Microkernel 1x1
    # ---------------------------------------------------------
.bottom_strip:
    movq    %r12, %rax
    andq    $-4, %rax
    movq    %rax, %r8               # i = M_main
.bottom_i_loop:
    cmpq    %r12, %r8
    jge     .done

    xorq    %r9, %r9                # j = 0
.bottom_j_loop:
    cmpq    %r13, %r9
    jge     .bottom_i_next

    # ---- Microkernel 1x1 (Scalar) ----
    pushq   %r8
    pushq   %r9

    # A pointer (row i)
    movq    %rbx, %rcx
    movq    8(%rsp), %rax           # i
    imulq   %rdi, %rax
    addq    %rax, %rcx

    # B pointer (col j)
    movq    %rbp, %r11
    movq    (%rsp), %r10            # j
    salq    $3, %r10
    addq    %r10, %r11

    # C pointer
    movq    %r15, %r9
    movq    8(%rsp), %r10           # i
    imulq   %rsi, %r10
    addq    %r10, %r9
    movq    (%rsp), %r10            # j
    salq    $3, %r10
    addq    %r10, %r9

    vmovsd  (%r9), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # Beta * C
    vmovsd  %xmm14, %xmm4           # Alpha

    movq    %r14, %r10              # K counter
.k_loop_1x1:
    vmovsd  (%r11), %xmm5           # B[k, j]
    mulsd   %xmm4, %xmm5            # Alpha * B
    vmovsd  (%rcx), %xmm6           # A[i, k]
    vfmadd231sd %xmm5, %xmm6, %xmm0

    addq    $8, %rcx
    addq    %rsi, %r11
    decq    %r10
    jnz     .k_loop_1x1

    vmovsd  %xmm0, (%r9)

    popq    %r9
    popq    %r8
    # ---- End Microkernel 1x1 ----

.bottom_j_next:
    incq    %r9
    jmp     .bottom_j_loop

.bottom_i_next:
    incq    %r8
    jmp     .bottom_i_loop

    # ---------------------------------------------------------
    # Epilogue
    # ---------------------------------------------------------
.done:
    popq    %r13
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
