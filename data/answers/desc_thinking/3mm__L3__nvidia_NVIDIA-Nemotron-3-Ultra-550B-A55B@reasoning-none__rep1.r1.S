#include <x86intrin.h>

.section .rodata
.align 32
permd_mask:
    .quad 0x0000000200000000
    .quad 0x0000000300000001
    .quad 0x0000004E0000004E
    .quad 0x0000004E0000004E

.section .text
.align 16
.globl mm3
.type mm3, @function

mm3:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm
    # r9=E, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save args
    movq    %rdi, %r13    # ni
    movq    %rsi, %r14    # nj
    movq    %rdx, %r15    # nk
    movq    %rcx, %rbx    # nl
    movq    %r8,  %r12    # nm
    movq    %r9,  %r9     # E
    movq    16(%rbp), %r10 # A
    movq    24(%rbp), %r11 # B
    movq    32(%rbp), %r8  # F
    movq    40(%rbp), %rcx # C
    movq    48(%rbp), %rdx # D
    movq    56(%rbp), %rdi # G

    # ---------------------------------------------------------
    # Step 1: Compute E = A * B  (ni x nk) * (nk x nj) -> (ni x nj)
    # E is row-major ni x nj. We compute tile 4x4 (ni x nj) per inner loop over nk.
    # We iterate i (0..ni-1), j (0..nj-1) in tiles of 4.
    # For each tile, we iterate k (0..nk-1).
    # Registers:
    #   r13 = ni, r14 = nj, r15 = nk, rbx = nl, r12 = nm
    #   r9 = E, r10 = A, r11 = B
    # ---------------------------------------------------------

    xorq    %rax, %rax        # i = 0
.loop_i_AB:
    cmpq    %r13, %rax
    jge     .done_AB

    xorq    %rcx, %rcx        # j = 0
.loop_j_AB:
    cmpq    %r14, %rcx
    jge     .next_i_AB

    # Check remaining rows/cols for tail handling
    movq    %r13, %rsi
    subq    %rax, %rsi
    cmpq    $4, %rsi
    jge     .full_tile_rows_AB
    # Tail rows (1,2,3)
    jmp     .tail_rows_AB_entry

.full_tile_rows_AB:
    movq    %r14, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jge     .full_tile_AB_4x4
    # Tail cols (1,2,3) but full rows
    jmp     .tail_cols_AB_entry

# ---------------------------------------------------------
# Full 4x4 Tile for E = A*B
# ---------------------------------------------------------
.full_tile_AB_4x4:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rsi, %rsi        # k = 0
.loop_k_AB_4x4:
    cmpq    %r15, %rsi
    jge     .store_E_4x4

    # Load A column k for 4 rows -> broadcast each to 4 lanes
    # A is ni x nk. Element (row, col) = row*nk + col.
    # Row = rax + row_offset (0..3). Col = rsi.
    # Address = r10 + (rax*%r15 + rsi)*8 for row 0.
    
    # Row i+0
    imulq   %r15, %rax, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    # Row i+1
    leaq    1(%rax), %r8
    imulq   %r15, %r8, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # Row i+2
    leaq    2(%rax), %r8
    imulq   %r15, %r8, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    # Row i+3
    leaq    3(%rax), %r8
    imulq   %r15, %r8, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # Load B row k, cols j..j+3 (4 doubles contiguous)
    # B is nk x nj. Row k, col j. Address = r11 + (rsi * nj + rcx) * 8
    imulq   %r14, %rsi, %r8
    leaq    (%r11, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm8

    # FMAs: Acc += A_col * B_row
    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm8, %ymm5, %ymm1
    vfmadd231pd %ymm8, %ymm6, %ymm2
    vfmadd231pd %ymm8, %ymm7, %ymm3

    incq    %rsi
    jmp     .loop_k_AB_4x4

.store_E_4x4:
    # Store ymm0..3 to E[rax:rax+3][rcx:rcx+3]
    # E is ni x nj. Row major.
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)
    
    leaq    1(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm1, (%r8, %rcx, 8)

    leaq    2(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm2, (%r8, %rcx, 8)

    leaq    3(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm3, (%r8, %rcx, 8)

    addq    $4, %rcx
    jmp     .loop_j_AB

# ---------------------------------------------------------
# Tail handling for AB (Rows < 4)
# ---------------------------------------------------------
.tail_rows_AB_entry:
    movq    %r14, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jge     .tail_rows_full_cols_AB
    jmp     .tail_rows_tail_cols_AB

.tail_rows_full_cols_AB:
    movq    %r13, %rsi
    subq    %rax, %rsi
    cmpq    $3, %rsi
    je      .tail_3_rows_AB
    cmpq    $2, %rsi
    je      .tail_2_rows_AB
    jmp     .tail_1_row_AB

.tail_3_rows_AB:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rsi, %rsi
.loop_k_AB_3r:
    cmpq    %r15, %rsi
    jge     .store_E_3r
    imulq   %r15, %rax, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    leaq    1(%rax), %r8
    imulq   %r15, %r8, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    
    leaq    2(%rax), %r8
    imulq   %r15, %r8, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    imulq   %r14, %rsi, %r8
    leaq    (%r11, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm7

    vfmadd231pd %ymm7, %ymm4, %ymm0
    vfmadd231pd %ymm7, %ymm5, %ymm1
    vfmadd231pd %ymm7, %ymm6, %ymm2
    incq    %rsi
    jmp     .loop_k_AB_3r
.store_E_3r:
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)
    leaq    1(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm1, (%r8, %rcx, 8)
    leaq    2(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm2, (%r8, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_j_AB

.tail_2_rows_AB:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rsi, %rsi
.loop_k_AB_2r:
    cmpq    %r15, %rsi
    jge     .store_E_2r
    imulq   %r15, %rax, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    leaq    1(%rax), %r8
    imulq   %r15, %r8, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    imulq   %r14, %rsi, %r8
    leaq    (%r11, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm6

    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm6, %ymm5, %ymm1
    incq    %rsi
    jmp     .loop_k_AB_2r
.store_E_2r:
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)
    leaq    1(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm1, (%r8, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_j_AB

.tail_1_row_AB:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.loop_k_AB_1r:
    cmpq    %r15, %rsi
    jge     .store_E_1r
    imulq   %r15, %rax, %r8
    leaq    (%r10, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    imulq   %r14, %rsi, %r8
    leaq    (%r11, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm5

    vfmadd231pd %ymm5, %ymm4, %ymm0
    incq    %rsi
    jmp     .loop_k_AB_1r
.store_E_1r:
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_j_AB

.tail_rows_tail_cols_AB:
    # Rows 1-3, Cols 1-3. Scalar fallback.
    movq    %r13, %rsi
    subq    %rax, %rsi
    movq    %r14, %r8
    subq    %rcx, %r8
    xorq    %r11, %r11
.loop_tail_r_AB:
    cmpq    %rsi, %r11
    jge     .next_i_AB
    xorq    %r10, %r10
.loop_tail_c_AB:
    cmpq    %r8, %r10
    jge     .next_tail_r_AB
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r12, %r12
.loop_tail_k_AB:
    cmpq    %r15, %r12
    jge     .store_tail_AB
    # A[rax+r11][r12]
    leaq    (%rax, %r11), %r13
    imulq   %r15, %r13, %r13
    leaq    (%r10, %r13, 8), %r13
    vmovsd  (%r13, %r12, 8), %xmm1
    # B[r12][rcx+r10]
    imulq   %r14, %r12, %r13
    leaq    (%r11, %r13, 8), %r13
    leaq    (%rcx, %r10), %r14
    vmovsd  (%r13, %r14, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r12
    jmp     .loop_tail_k_AB
.store_tail_AB:
    leaq    (%rax, %r11), %r12
    imulq   %r14, %r12, %r12
    leaq    (%r9, %r12, 8), %r12
    leaq    (%rcx, %r10), %r13
    vmovsd  %xmm0, (%r12, %r13, 8)
    incq    %r10
    jmp     .loop_tail_c_AB
.next_tail_r_AB:
    incq    %r11
    jmp     .loop_tail_r_AB

.next_i_AB:
    addq    $4, %rax
    jmp     .loop_i_AB

.done_AB:
    # ---------------------------------------------------------
    # Step 2: Compute F = C * D  (nj x nm) * (nm x nl) -> (nj x nl)
    # F is row-major nj x nl. (Pointer in r8)
    # C is nj x nm (rcx), D is nm x nl (rdx)
    # Iterate j (0..nj-1), l (0..nl-1) tiles 4x4. Inner loop m (0..nm-1).
    # ---------------------------------------------------------
    xorq    %rax, %rax        # j = 0
.loop_j_CD:
    cmpq    %r14, %rax
    jge     .done_CD

    xorq    %rcx, %rcx        # l = 0
.loop_l_CD:
    cmpq    %rbx, %rcx
    jge     .next_j_CD

    movq    %r14, %rsi
    subq    %rax, %rsi
    cmpq    $4, %rsi
    jge     .full_tile_rows_CD
    jmp     .tail_rows_CD_entry

.full_tile_rows_CD:
    movq    %rbx, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jge     .full_tile_CD_4x4
    jmp     .tail_cols_CD_entry

.full_tile_CD_4x4:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rsi, %rsi        # m = 0
.loop_m_CD_4x4:
    cmpq    %r12, %rsi
    jge     .store_F_4x4

    # Load C rows (rax..rax+3, col m) -> 4 scalars broadcast
    imulq   %r12, %rax, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    leaq    1(%rax), %r8
    imulq   %r12, %r8, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    leaq    2(%rax), %r8
    imulq   %r12, %r8, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    leaq    3(%rax), %r8
    imulq   %r12, %r8, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # Load D row m, cols l..l+3 (4 doubles)
    imulq   %rbx, %rsi, %r8
    leaq    (%rdx, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm8

    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm8, %ymm5, %ymm1
    vfmadd231pd %ymm8, %ymm6, %ymm2
    vfmadd231pd %ymm8, %ymm7, %ymm3

    incq    %rsi
    jmp     .loop_m_CD_4x4

.store_F_4x4:
    # Store to F (r8). F is nj x nl.
    movq    %r8, %r9            # F pointer saved in r9
    imulq   %rbx, %rax, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm0, (%r10, %rcx, 8)

    leaq    1(%rax), %r10
    imulq   %rbx, %r10, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm1, (%r10, %rcx, 8)

    leaq    2(%rax), %r10
    imulq   %rbx, %r10, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm2, (%r10, %rcx, 8)

    leaq    3(%rax), %r10
    imulq   %rbx, %r10, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm3, (%r10, %rcx, 8)

    addq    $4, %rcx
    jmp     .loop_l_CD

.tail_rows_CD_entry:
    movq    %rbx, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jge     .tail_rows_full_cols_CD
    jmp     .tail_rows_tail_cols_CD

.tail_rows_full_cols_CD:
    movq    %r14, %rsi
    subq    %rax, %rsi
    cmpq    $3, %rsi
    je      .tail_3_rows_CD
    cmpq    $2, %rsi
    je      .tail_2_rows_CD
    jmp     .tail_1_row_CD

.tail_3_rows_CD:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rsi, %rsi
.loop_m_CD_3r:
    cmpq    %r12, %rsi
    jge     .store_F_3r
    imulq   %r12, %rax, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    leaq    1(%rax), %r8
    imulq   %r12, %r8, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    
    leaq    2(%rax), %r8
    imulq   %r12, %r8, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    imulq   %rbx, %rsi, %r8
    leaq    (%rdx, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm7

    vfmadd231pd %ymm7, %ymm4, %ymm0
    vfmadd231pd %ymm7, %ymm5, %ymm1
    vfmadd231pd %ymm7, %ymm6, %ymm2
    incq    %rsi
    jmp     .loop_m_CD_3r
.store_F_3r:
    movq    %r8, %r9
    imulq   %rbx, %rax, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm0, (%r10, %rcx, 8)
    leaq    1(%rax), %r10
    imulq   %rbx, %r10, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm1, (%r10, %rcx, 8)
    leaq    2(%rax), %r10
    imulq   %rbx, %r10, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm2, (%r10, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_l_CD

.tail_2_rows_CD:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rsi, %rsi
.loop_m_CD_2r:
    cmpq    %r12, %rsi
    jge     .store_F_2r
    imulq   %r12, %rax, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    leaq    1(%rax), %r8
    imulq   %r12, %r8, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    imulq   %rbx, %rsi, %r8
    leaq    (%rdx, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm6

    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm6, %ymm5, %ymm1
    incq    %rsi
    jmp     .loop_m_CD_2r
.store_F_2r:
    movq    %r8, %r9
    imulq   %rbx, %rax, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm0, (%r10, %rcx, 8)
    leaq    1(%rax), %r10
    imulq   %rbx, %r10, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm1, (%r10, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_l_CD

.tail_1_row_CD:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.loop_m_CD_1r:
    cmpq    %r12, %rsi
    jge     .store_F_1r
    imulq   %r12, %rax, %r8
    leaq    (%rcx, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    imulq   %rbx, %rsi, %r8
    leaq    (%rdx, %r8, 8), %r8
    vmovupd (%r8, %rcx, 8), %ymm5

    vfmadd231pd %ymm5, %ymm4, %ymm0
    incq    %rsi
    jmp     .loop_m_CD_1r
.store_F_1r:
    movq    %r8, %r9
    imulq   %rbx, %rax, %r10
    leaq    (%r9, %r10, 8), %r10
    vmovupd %ymm0, (%r10, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_l_CD

.tail_rows_tail_cols_CD:
    movq    %r14, %rsi
    subq    %rax, %rsi
    movq    %rbx, %r8
    subq    %rcx, %r8
    xorq    %r11, %r11
.loop_tail_r_CD:
    cmpq    %rsi, %r11
    jge     .next_j_CD
    xorq    %r10, %r10
.loop_tail_c_CD:
    cmpq    %r8, %r10
    jge     .next_tail_r_CD
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r9, %r9
.loop_tail_m_CD:
    cmpq    %r12, %r9
    jge     .store_tail_CD
    leaq    (%rax, %r11), %r13
    imulq   %r12, %r13, %r13
    leaq    (%rcx, %r13, 8), %r13
    vmovsd  (%r13, %r9, 8), %xmm1
    imulq   %rbx, %r9, %r13
    leaq    (%rdx, %r13, 8), %r13
    leaq    (%rcx, %r10), %r14
    vmovsd  (%r13, %r14, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r9
    jmp     .loop_tail_m_CD
.store_tail_CD:
    movq    %r8, %r12         # F ptr
    leaq    (%rax, %r11), %r13
    imulq   %rbx, %r13, %r13
    leaq    (%r12, %r13, 8), %r12
    leaq    (%rcx, %r10), %r13
    vmovsd  %xmm0, (%r12, %r13, 8)
    incq    %r10
    jmp     .loop_tail_c_CD
.next_tail_r_CD:
    incq    %r11
    jmp     .loop_tail_r_CD

.next_j_CD:
    addq    $4, %rax
    jmp     .loop_j_CD

.done_CD:
    # ---------------------------------------------------------
    # Step 3: Compute G = E * F  (ni x nj) * (nj x nl) -> (ni x nl)
    # E is ni x nj (r9), F is nj x nl (r8), G is ni x nl (rdi)
    # Iterate i (0..ni-1), l (0..nl-1) tiles 4x4. Inner loop j (0..nj-1).
    # ---------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.loop_i_EF:
    cmpq    %r13, %rax
    jge     .done_EF

    xorq    %rcx, %rcx        # l = 0
.loop_l_EF:
    cmpq    %rbx, %rcx
    jge     .next_i_EF

    movq    %r13, %rsi
    subq    %rax, %rsi
    cmpq    $4, %rsi
    jge     .full_tile_rows_EF
    jmp     .tail_rows_EF_entry

.full_tile_rows_EF:
    movq    %rbx, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jge     .full_tile_EF_4x4
    jmp     .tail_cols_EF_entry

.full_tile_EF_4x4:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rsi, %rsi        # j = 0
.loop_j_EF_4x4:
    cmpq    %r14, %rsi
    jge     .store_G_4x4

    # Load E rows (rax..rax+3, col rsi) -> 4 scalars broadcast
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    leaq    1(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    leaq    2(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    leaq    3(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm7
    vbroadcastsd %xmm7, %ymm7

    # Load F row rsi, cols rcx..rcx+3 (4 doubles)
    movq    %r8, %r10           # F ptr
    imulq   %rbx, %rsi, %r11
    leaq    (%r10, %r11, 8), %r11
    vmovupd (%r11, %rcx, 8), %ymm8

    vfmadd231pd %ymm8, %ymm4, %ymm0
    vfmadd231pd %ymm8, %ymm5, %ymm1
    vfmadd231pd %ymm8, %ymm6, %ymm2
    vfmadd231pd %ymm8, %ymm7, %ymm3

    incq    %rsi
    jmp     .loop_j_EF_4x4

.store_G_4x4:
    imulq   %rbx, %rax, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)

    leaq    1(%rax), %r8
    imulq   %rbx, %r8, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm1, (%r8, %rcx, 8)

    leaq    2(%rax), %r8
    imulq   %rbx, %r8, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm2, (%r8, %rcx, 8)

    leaq    3(%rax), %r8
    imulq   %rbx, %r8, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm3, (%r8, %rcx, 8)

    addq    $4, %rcx
    jmp     .loop_l_EF

.tail_rows_EF_entry:
    movq    %rbx, %rsi
    subq    %rcx, %rsi
    cmpq    $4, %rsi
    jge     .tail_rows_full_cols_EF
    jmp     .tail_rows_tail_cols_EF

.tail_rows_full_cols_EF:
    movq    %r13, %rsi
    subq    %rax, %rsi
    cmpq    $3, %rsi
    je      .tail_3_rows_EF
    cmpq    $2, %rsi
    je      .tail_2_rows_EF
    jmp     .tail_1_row_EF

.tail_3_rows_EF:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rsi, %rsi
.loop_j_EF_3r:
    cmpq    %r14, %rsi
    jge     .store_G_3r
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    leaq    1(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    
    leaq    2(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm6
    vbroadcastsd %xmm6, %ymm6

    movq    %r8, %r10
    imulq   %rbx, %rsi, %r11
    leaq    (%r10, %r11, 8), %r11
    vmovupd (%r11, %rcx, 8), %ymm7

    vfmadd231pd %ymm7, %ymm4, %ymm0
    vfmadd231pd %ymm7, %ymm5, %ymm1
    vfmadd231pd %ymm7, %ymm6, %ymm2
    incq    %rsi
    jmp     .loop_j_EF_3r
.store_G_3r:
    imulq   %rbx, %rax, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)
    leaq    1(%rax), %r8
    imulq   %rbx, %r8, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm1, (%r8, %rcx, 8)
    leaq    2(%rax), %r8
    imulq   %rbx, %r8, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm2, (%r8, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_l_EF

.tail_2_rows_EF:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %rsi, %rsi
.loop_j_EF_2r:
    cmpq    %r14, %rsi
    jge     .store_G_2r
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    
    leaq    1(%rax), %r8
    imulq   %r14, %r8, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    movq    %r8, %r10
    imulq   %rbx, %rsi, %r11
    leaq    (%r10, %r11, 8), %r11
    vmovupd (%r11, %rcx, 8), %ymm6

    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm6, %ymm5, %ymm1
    incq    %rsi
    jmp     .loop_j_EF_2r
.store_G_2r:
    imulq   %rbx, %rax, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)
    leaq    1(%rax), %r8
    imulq   %rbx, %r8, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm1, (%r8, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_l_EF

.tail_1_row_EF:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.loop_j_EF_1r:
    cmpq    %r14, %rsi
    jge     .store_G_1r
    imulq   %r14, %rax, %r8
    leaq    (%r9, %r8, 8), %r8
    vmovsd  (%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    movq    %r8, %r10
    imulq   %rbx, %rsi, %r11
    leaq    (%r10, %r11, 8), %r11
    vmovupd (%r11, %rcx, 8), %ymm5

    vfmadd231pd %ymm5, %ymm4, %ymm0
    incq    %rsi
    jmp     .loop_j_EF_1r
.store_G_1r:
    imulq   %rbx, %rax, %r8
    leaq    (%rdi, %r8, 8), %r8
    vmovupd %ymm0, (%r8, %rcx, 8)
    addq    $4, %rcx
    jmp     .loop_l_EF

.tail_rows_tail_cols_EF:
    movq    %r13, %rsi
    subq    %rax, %rsi
    movq    %rbx, %r8
    subq    %rcx, %r8
    xorq    %r11, %r11
.loop_tail_r_EF:
    cmpq    %rsi, %r11
    jge     .next_i_EF
    xorq    %r10, %r10
.loop_tail_c_EF:
    cmpq    %r8, %r10
    jge     .next_tail_r_EF
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r12, %r12
.loop_tail_j_EF:
    cmpq    %r14, %r12
    jge     .store_tail_EF
    leaq    (%rax, %r11), %r13
    imulq   %r14, %r13, %r13
    leaq    (%r9, %r13, 8), %r13
    vmovsd  (%r13, %r12, 8), %xmm1
    movq    %r8, %r13
    imulq   %rbx, %r12, %r13
    leaq    (%r13, %r13, 8), %r13
    leaq    (%rcx, %r10), %r14
    vmovsd  (%r13, %r14, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r12
    jmp     .loop_tail_j_EF
.store_tail_EF:
    imulq   %rbx, %rax, %r12
    leaq    (%rdi, %r12, 8), %r12
    leaq    (%rax, %r11), %r13
    imulq   %rbx, %r13, %r13
    leaq    (%r12, %r13, 8), %r12
    leaq    (%rcx, %r10), %r13
    vmovsd  %xmm0, (%r12, %r13, 8)
    incq    %r10
    jmp     .loop_tail_c_EF
.next_tail_r_EF:
    incq    %r11
    jmp     .loop_tail_r_EF

.next_i_EF:
    addq    $4, %rax
    jmp     .loop_i_EF

.done_EF:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
