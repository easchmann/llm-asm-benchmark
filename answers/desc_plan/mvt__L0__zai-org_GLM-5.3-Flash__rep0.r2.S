    .text
    .globl  mvt
    .type   mvt, @function

mvt:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    mov     %rdi, %r15          # r15 = n
    mov     %rdi, %rbx
    shl     $3, %rbx            # rbx = 8*n : byte stride between rows of A
    mov     %rcx, %rbp          # rbp = y_1 base
    mov     %r9,  %r13          # r13 = A base
    mov     %r8,  %r14          # r14 = y_2 base
    mov     %rsi, %r12          # r12 = x1 base
                                # rdx = x2 base (kept untouched for loop 2)

# ---------------- LOOP 1: x1[i] += sum_j A[i*n+j]*y_1[j] ----------------
# Rows handled i = n-1 down to 0 (per-row results are independent).
# Inner j: 4-wide vector groups, all index-addressed off the row base,
# scalar tail (n & 3 elements) uses the same index, accumulated in xmm3.

    mov     %r15, %r9
    dec     %r9                 # r9 = i = n-1

.L1_i:
    vpxor   %xmm0, %xmm0, %xmm0     # ymm0 = vector accumulator = 0
    vpxor   %xmm3, %xmm3, %xmm3     # xmm3 = scalar tail accumulator = 0
    mov     %r9, %rax
    imul    %rbx, %rax              # rax = i * 8n (byte offset of row i)
    lea     (%r13,%rax,1), %r11     # r11 = &A[i][0]
    mov     %r15, %rcx
    shr     $2, %rcx                # number of 4-wide vector groups
    xor     %eax, %eax              # rax = j index
    jrcxz   .L1_tail
.L1_vec:
    vmovupd (%rbp,%rax,8), %ymm1    # y_1[j .. j+3]
    vfmadd231pd (%r11,%rax,8), %ymm1, %ymm0   # acc += y_1 * A[i][j..]
    add     $4, %rax
    dec     %rcx
    jnz     .L1_vec
.L1_tail:
    mov     %r15, %rdi
    and     $3, %rdi                # tail count = n & 3
    jz      .L1_reduce
.L1_tail_loop:
    vmovsd  (%r11,%rax,8), %xmm1    # A[i][j]
    vmulsd  (%rbp,%rax,8), %xmm1, %xmm1   # * y_1[j]
    vaddsd  %xmm1, %xmm3, %xmm3
    inc     %rax                    # j++
    dec     %rdi
    jnz     .L1_tail_loop
.L1_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # {l0+l2, l1+l3}
    vpermilpd $1, %xmm0, %xmm1      # swap the pair
    vaddsd  %xmm1, %xmm0, %xmm0     # sum of the 4 lanes
    vaddsd  %xmm3, %xmm0, %xmm0     # + scalar tail
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0    # + x1[i]
    vmovsd  %xmm0, (%r12,%r9,8)
    dec     %r9
    jns     .L1_i                   # continue down to i = 0

# ---------------- LOOP 2: x2[i] += sum_j A[j*n+i]*y_2[j] ----------------
# Vectorized over blocks of 4 consecutive i, so A[j][b..b+3] is one
# contiguous 32-byte load per j. Remaining columns handled scalar.
# rdx = x2 cursor, r9 = column byte offset, r10 = A cursor down the rows,
# r8 = y_2 cursor.

    xor     %r9d, %r9d          # r9 = 0 (always initialized, even if no blocks)
    mov     %r15, %rcx
    shr     $2, %rcx            # number of full 4-column blocks
    jz      .L2_rem

.L2_block:
    vmovupd (%rdx), %ymm0           # x2[b .. b+3] initial values
    mov     %r14, %r8               # r8 = &y_2[0]
    lea     (%r13,%r9,1), %r10      # r10 = &A[0][b]
    mov     %r15, %r11              # exactly n j-iterations
.L2_vec:
    vbroadcastsd (%r8), %ymm1       # y_2[j]
    vmovupd (%r10), %ymm2           # A[j][b .. b+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    add     $8, %r8                 # next y_2 element
    add     %rbx, %r10              # next row of A (same 4 columns)
    dec     %r11
    jnz     .L2_vec
    vmovupd %ymm0, (%rdx)           # write the block back to x2
    add     $32, %rdx               # next block of x2
    add     $32, %r9                # next block column offset in A
    dec     %rcx
    jnz     .L2_block

.L2_rem:
    mov     %r15, %rcx
    and     $3, %rcx                # leftover columns = n & 3
    jz      .L2_done
.L2_col:
    vmovsd  (%rdx), %xmm0           # x2[i]
    lea     (%r13,%r9,1), %r10      # r10 = &A[0][i]
    mov     %r14, %r8               # r8 = &y_2[0]
    mov     %r15, %r11
.L2_j:
    vmovsd  (%r10), %xmm1           # A[j][i]
    vmulsd  (%r8), %xmm1, %xmm1     # * y_2[j]
    vaddsd  %xmm1, %xmm0, %xmm0
    add     %rbx, %r10              # next row of A
    add     $8, %r8                 # next y_2 element
    dec     %r11
    jnz     .L2_j
    vmovsd  %xmm0, (%rdx)
    add     $8, %rdx                # next leftover column
    add     $8, %r9
    dec     %rcx
    jnz     .L2_col

.L2_done:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mvt, .-mvt
