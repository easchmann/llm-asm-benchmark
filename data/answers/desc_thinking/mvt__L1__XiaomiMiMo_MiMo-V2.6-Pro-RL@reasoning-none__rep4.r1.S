    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Arguments:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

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

    # ---------------------------------------------------------------------------
    # Part 1: x1[i] += sum_j A[i][j] * y_1[j]
    # ---------------------------------------------------------------------------
    # Fast path for small n or unaligned pointers: scalar loop
    cmp     $8, %r12
    jl      .part1_scalar

    # Check alignment of A and y_1 for 32-byte (we don't strictly need it with vmovupd,
    # but it's simpler to just use vmovupd everywhere and don't care about alignment)
    # We'll just use unaligned loads, and process 8 doubles per iteration.

.part1_vec_setup:
    xor     %rbx, %rbx          # rbx = row index i

.part1_vec_row_loop:
    cmp     %r12, %rbx
    jge     .part1_done

    # compute row offset = i * n * 8
    mov     %rbx, %rax
    imul    %r12, %rax          # rax = i * n
    lea     (%r9, %rax, 8), %rdi    # rdi = A + (i*n)*8 = &A[i][0]

    # accumulators
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    mov     %rcx, %r8           # r8 = y_1 pointer (reset each row)
    mov     %r12, %rax          # rax = n (columns remaining)

.part1_vec_col_loop:
    cmp     $1, %rax
    jl      .part1_vec_reduce

    # Process 8 doubles at once if possible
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
    # Process 4 doubles
    cmp     $4, %rax
    jl      .part1_vec_tail2

    vmovupd (%rdi), %ymm4
    vmovupd (%r8), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm2

    add     $32, %rdi
    add     $32, %r8
    sub     $4, %rax
    jmp     .part1_vec_tail

.part1_vec_tail2:
    # scalar tail
    test    %rax, %rax
    jz      .part1_vec_reduce

    vmovsd  (%rdi), %xmm8
    vmovsd  (%r8), %xmm9
    vfmadd231sd %xmm9, %xmm8, %xmm10

    add     $8, %rdi
    add     $8, %r8
    dec     %rax
    jmp     .part1_vec_tail2

.part1_vec_reduce:
    # Combine accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0   # (in case we use it)

    # horizontal add
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # add scalar tail (xmm10)
    vaddsd  %xmm10, %xmm0, %xmm0

    # load x1[i]
    vmovsd  (%r13, %rbx, 8), %xmm1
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
    imul    %r12, %rax          # rax = i * n
    lea     (%r9, %rax, 8), %rdi    # rdi = &A[i][0]

    vpxor   %xmm0, %xmm0, %xmm0

    mov     %rcx, %r8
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

    # ---------------------------------------------------------------------------
    # Part 2: x2[i] += sum_j A[j][i] * y_2[j]
    # ---------------------------------------------------------------------------

    cmp     $4, %r12
    jl      .part2_scalar

    # Vectorized version: process 4 columns at a time (broadcast-based)
    # For each block of 4 columns, we need to sum over rows j.
    # A[j][i] for i in [block..block+3] is 4 contiguous doubles at A[j*n + block*... no, block offset]
    # Actually A[j*n + i], for i block of 4, is 4 contiguous doubles at &A[j*n + block_off]
    # We load those 4 doubles into ymm (4 doubles = 32 bytes) and multiply by broadcast(y_2[j])

    xor     %rbx, %rbx          # block start index

.part2_vec_block_loop:
    # check if 4 columns remain
    mov     %r12, %rax
    sub     %rbx, %rax          # rax = remaining columns
    cmp     $4, %rax
    jl      .part2_vec_tail_loop

    # Initialize accumulator for these 4 columns
    vpxor   %ymm0, %ymm0, %ymm0

    mov     %rbx, %rdi
    shl     $3, %rdi            # rdi = block_start * 8
    add     %r9, %rdi           # rdi = &A[0][block_start]

    mov     %r8, %r10           # r10 = y_2 pointer
    mov     %r12, %rax          # rax = n rows

.part2_vec_row_loop:
    test    %rax, %rax
    jz      .part2_vec_row_done

    vmovupd (%rdi), %ymm1               # load 4 A[j][block..block+3]
    vbroadcastsd (%r10), %ymm2          # load y_2[j]

    vfmadd231pd %ymm2, %ymm1, %ymm0

    # advance to next row: add n*8 bytes to rdi
    lea     (%rdi, %r12, 8), %rdi
    add     $8, %r10
    dec     %rax
    jmp     .part2_vec_row_loop

.part2_vec_row_done:
    # reduce ymm0 into 4 scalar values and add to x2[block..block+3]
    vmovupd %ymm0, (%rsp)    # we need some scratch space... use stack

    # Actually let's just add directly with a loop over 4 lanes using extract
    # Easier: store ymm0 to stack, then scalar add.
    # Need stack space! Adjust stack.

    # Hmm, better approach: just do scalar adds with extract.

    # Lane 0
    vmovsd  (%r14, %rbx, 8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14, %rbx, 8)

    # Lane 1
    vextractf128 $1, %ymm0, %xmm4       # not quite, we need lane 1 which is in xmm0[1]
    # Easier: move individual lanes
    # Use vpermpd or just back to memory.
    # Actually simplest: use vpextrq or extract via vextractf128 + vmovhlps

    # Let's just use a simpler approach with stack:
    # But we haven't allocated stack space. Let's do it now in a cleaner way.
    
    # Actually, let's fix the whole Part 2 vector path cleanly at the top by allocating
    # a small stack buffer. But for now, we can use:
    #   vextractf64x2 / vextracti128

    # Simplest correct extraction without extra memory:
    # vpextrq doesn't work directly on float ymm? Let's use vpermpd or shuffles.

    # A robust way: store to stack and read back scalars.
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

.part2_vec_tail_col:
    cmp     %r12, %rbx
    jge     .part2_done

    # compute sum_j A[j][rbx] * y_2[j]
    vpxor   %xmm0, %xmm0, %xmm0

    mov     %rbx, %rdi
    shl     $3, %rdi
    add     %r9, %rdi           # rdi = &A[0][col] (start of column in row 0)

    mov     %r8, %r10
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
    jmp     .part2_vec_tail_col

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

    mov     %r8, %r10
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
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
