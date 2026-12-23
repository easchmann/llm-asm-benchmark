    .text
    .globl mvt
    .type mvt, @function

/*
 * void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
 * Arguments (System V):
 *   rdi = n
 *   rsi = x1
 *   rdx = x2
 *   rcx = y_1
 *   r8  = y_2
 *   r9  = A
 */

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments to callee-saved registers
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = x1
    mov     %rdx, %r14          # r14 = x2
    mov     %rcx, %r15          # r15 = y_1
    # Save y_2 (r8) on the stack to avoid clobbering it
    sub     $8, %rsp            # Align stack to 16 bytes
    mov     %r8, (%rsp)         # Save y_2

    # =========================================================================
    # Part 1: x1[i] += sum_j A[i][j] * y_1[j]
    # =========================================================================

    # Scalar loop for n < 8
    cmp     $8, %r12
    jl      .part1_scalar

    xor     %rbx, %rbx          # rbx = row index i

.part1_vec_row_loop:
    cmp     %r12, %rbx
    jge     .part1_done

    # Compute row offset = i * n * 8
    mov     %rbx, %rax
    imul    %r12, %rax          # rax = i * n
    lea     (%r9, %rax, 8), %rdi    # rdi = &A[i][0]

    # Accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    mov     %r15, %r8           # r8 = y_1 pointer
    mov     %r12, %rax          # rax = n (columns)

.part1_vec_col_loop:
    cmp     $8, %rax
    jl      .part1_vec_tail

    vmovupd (%rdi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmovupd (%r8), %ymm6
    vmovupd 32(%r8), %ymm7

    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm7, %ymm5, %ymm1

    add     $64, %rdi
    add     $64, %r8
    sub     $8, %rax
    jmp     .part1_vec_col_loop

.part1_vec_tail:
    # Process remaining 4 doubles if possible
    cmp     $4, %rax
    jl      .part1_vec_tail2

    vmovupd (%rdi), %ymm4
    vmovupd (%r8), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm1

    add     $32, %rdi
    add     $32, %r8
    sub     $4, %rax

.part1_vec_tail2:
    # Scalar tail
    test    %rax, %rax
    jz      .part1_vec_reduce

    vmovsd  (%rdi), %xmm8
    vmovsd  (%r8), %xmm9
    vfmadd231sd %xmm9, %xmm8, %ymm10  # Acc used as scalar - keep in xmm10 (zeroed)

    add     $8, %rdi
    add     $8, %r8
    dec     %rax
    jmp     .part1_vec_tail2

.part1_vec_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal add
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Load x1[i], add scalar tail (zeros if any) and store
    vmovsd  (%r13, %rbx, 8), %xmm1
    vaddsd  %ymm10, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rbx, 8)

    inc     %rbx
    jmp     .part1_vec_row_loop

# ---------------------------------------------------------------------------
# Scalar fallback for Part 1
# ---------------------------------------------------------------------------
.part1_scalar:
    xor     %rbx, %rbx          # i = 0

.part1_scalar_row_loop:
    cmp     %r12, %rbx
    jge     .part1_done

    mov     %rbx, %rax
    imul    %r12, %rax
    lea     (%r9, %rax, 8), %rdi

    vpxor   %xmm0, %xmm0, %xmm0

    mov     %r15, %r8
    mov     %r12, %rax

.part1_scalar_col_loop:
    test    %rax, %rax
    jz      .part1_scalar_sum_done

    vmovsd  (%rdi), %xmm1
    vmovsd  (%r8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    add     $8, %rdi
    add     $8, %r8
    dec     %rax
    jmp     .part1_scalar_col_loop

.part1_scalar_sum_done:
    vmovsd  (%r13, %rbx, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13, %rbx, 8)

    inc     %rbx
    jmp     .part1_scalar_row_loop

.part1_done:

    # =========================================================================
    # Part 2: x2[i] += sum_j A[j][i] * y_2[j]
    # =========================================================================

    cmp     $4, %r12
    jl      .part2_scalar

    # Vectorized version: process 4 columns at a time
    xor     %rbx, %rbx          # block start index

.part2_vec_block_loop:
    mov     %r12, %rax
    sub     %rbx, %rax          # rax = remaining columns
    cmp     $4, %rax
    jl      .part2_vec_tail_loop

    vpxor   %ymm0, %ymm0, %ymm0 # Clear accumulator for 4 columns

    mov     %rbx, %rdi
    shl     $3, %rdi            # rdi = block_start * 8
    add     %r9, %rdi           # rdi = &A[0][block_start]

    mov     (%rsp), %r10        # r10 = y_2 pointer
    mov     %r12, %rax          # rax = n rows

.part2_vec_row_loop:
    test    %rax, %rax
    jz      .part2_vec_row_done

    vmovupd (%rdi), %ymm1               # load 4 A[j][block..block+3]
    vbroadcastsd (%r10), %ymm2          # load y_2[j]

    vfmadd231pd %ymm2, %ymm1, %ymm0

    # Advance to next row: add n*8 bytes
    lea     (%rdi, %r12, 8), %rdi
    add     $8, %r10
    dec     %rax
    jmp     .part2_vec_row_loop

.part2_vec_row_done:
    # Store accumulator on stack and read back scalars
    sub     $32, %rsp
    vmovupd %ymm0, (%rsp)

    vmovsd  (%rsp), %xmm3
    vmovsd  (%r14, %rbx, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14, %rbx, 8)

    vmovsd  8(%rsp), %xmm3
    vmovsd  8(%r14, %rbx, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, 8(%r14, %rbx, 8)

    vmovsd  16(%rsp), %xmm3
    vmovsd  16(%r14, %rbx, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, 16(%r14, %rbx, 8)

    vmovsd  24(%rsp), %xmm3
    vmovsd  24(%r14, %rbx, 8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, 24(%r14, %rbx, 8)

    add     $32, %rsp

    add     $4, %rbx
    jmp     .part2_vec_block_loop

.part2_vec_tail_loop:
    # scalar columns from rbx to r12-1
    cmp     %r12, %rbx
    jge     .part2_done

    vpxor   %xmm0, %xmm0, %xmm0

    mov     %rbx, %rdi
    shl     $3, %rdi
    add     %r9, %rdi           # rdi = &A[0][col] (start of column in row 0)

    mov     (%rsp), %r10        # r10 = y_2 pointer
    mov     %r12, %rax

.part2_vec_tail_row:
    test    %rax, %rax
    jz      .part2_vec_tail_sum_done

    vmovsd  (%rdi), %xmm1
    vmovsd  (%r10), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    lea     (%rdi, %r12, 8), %rdi
    add     $8, %r10
    dec     %rax
    jmp     .part2_vec_tail_row

.part2_vec_tail_sum_done:
    vmovsd  (%r14, %rbx, 8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14, %rbx, 8)

    inc     %rbx
    jmp     .part2_vec_tail_loop

# ---------------------------------------------------------------------------
# Scalar fallback for Part 2
# ---------------------------------------------------------------------------
.part2_scalar:
    xor     %rbx, %rbx

.part2_scalar_col_loop:
    cmp     %r12, %rbx
    jge     .part2_done

    vpxor   %xmm0, %xmm0, %xmm0

    mov     %rbx, %rdi
    shl     $3, %rdi
    add     %r9, %rdi           # rdi = &A[0][col]

    mov     (%rsp), %r10        # r10 = y_2 pointer
    mov     %r12, %rax

.part2_scalar_row:
    test    %rax, %rax
    jz      .part2_scalar_sum_done

    vmovsd  (%rdi), %xmm1
    vmovsd  (%r10), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    lea     (%rdi, %r12, 8), %rdi
    add     $8, %r10
    dec     %rax
    jmp     .part2_scalar_row

.part2_scalar_sum_done:
    vmovsd  (%r14, %rbx, 8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14, %rbx, 8)

    inc     %rbx
    jmp     .part2_scalar_col_loop

.part2_done:

    # Epilogue
    add     $8, %rsp            # De-allocate stack space
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
