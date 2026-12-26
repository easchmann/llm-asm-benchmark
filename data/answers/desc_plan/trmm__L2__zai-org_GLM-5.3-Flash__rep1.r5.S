# trmm.S — B = alpha * A^T B, A unit lower triangular (only strictly lower part used)
# GNU assembler, AT&T syntax, x86-64 SysV Linux
#     rdi = m, rsi = n, xmm0 = alpha, rdx = A (m x m), rcx = B (m x n)
#
# For each row i (ascending):  row_i <- alpha * ( row_i + sum_{k>i} A(k,i) * row_k )
# Rows k > i are still unwritten when row i is updated, so in-place is safe.
# Only the strictly lower part of A is ever read: k-loops run i+1 .. m-1.
#
# A's row stride is 8*m bytes, B's row stride is 8*n bytes; they differ in
# general. %r13 carries the A stride (used to walk down a column of A),
# %rbp carries the B stride (used to walk across rows of B).
#
# &A(i+1, i) = A + (i+1)*8m + i*8 = A + 8m + i*(8m + 8).  The A-column start
# pointer is kept in %rcx (free once B has been moved out of it) and advanced
# incrementally by 8m + 8 per outer iteration.  It is never dereferenced when
# there are no k-iterations left (i = m-1), so it may transiently point just
# past the end of A.
#
# Within a row, the current chunk of columns starts at %r8.  The inner-k
# source pointer %r9 must therefore be r8 + 8n (row i+1 at the SAME columns),
# NOT rbx + 8n (which would read column 0 of the following rows).
#
# Prologue saves five callee-saved registers (rbx, rbp, r12, r13, r14) and the
# epilogue restores them ALL, in reverse order.

    .text
    .globl trmm
    .type  trmm, @function
    .p2align 4

# SETK: r12 <- &A(i+1, i), r11 <- m - i - 1 (k-loop count).
# Uses: %rcx (precomputed per-i A-column start), %r10 = i, %rdi = m.
# Clobbers nothing outside r11/r12.
.macro SETK
    mov     %rcx, %r12          # r12 = &A(i+1, i)
    mov     %rdi, %r11
    sub     %r10, %r11          # m - i
    dec     %r11                # m - i - 1
.endm

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %r13
    shl     $3, %r13            # r13 = 8*m (row stride of A, in bytes)
    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, %rbp          # rbp = 8*n (row stride of B, in bytes)
    mov     %rdx, %r14          # r14 = A
    mov     %rcx, %rbx          # rbx = B row i base (B pointer now in rbx)
    vbroadcastsd %xmm0, %ymm0   # alpha in all lanes; low lane still alpha
    lea     (%r14,%r13), %rcx   # rcx = A + 8m = &A(1,0)  (i = 0 case)
    xor     %r10d, %r10d        # i = 0

.Louter:
    mov     %rbx, %r8           # r8 = current column pointer within row i

    # ---------- Stage V: 16-double blocks ----------
    mov     %rsi, %rax
    shr     $4, %rax            # n >> 4 blocks
    test    %rax, %rax
    jz      .LstageA
.Lv_blk:
    # r9 = pointer to B(k, jblock): row i+1, same columns as the chunk at %r8
    mov     %r8, %r9
    add     %rbp, %r9
    SETK
    vmovupd (%r8), %ymm1
    vmovupd 32(%r8), %ymm2
    vmovupd 64(%r8), %ymm3
    vmovupd 96(%r8), %ymm4
    test    %r11, %r11
    jz      .Lv_st
.Lv_k:
    vbroadcastsd (%r12), %ymm5      # A(k,i) in all lanes
    vmulpd  (%r9), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  32(%r9), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  64(%r9), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    vmulpd  96(%r9), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    add     %r13, %r12              # next A(k,i): down column i, A-stride
    add     %rbp, %r9               # next row of B at the same columns
    dec     %r11
    jnz     .Lv_k
.Lv_st:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm1, (%r8)
    vmovupd %ymm2, 32(%r8)
    vmovupd %ymm3, 64(%r8)
    vmovupd %ymm4, 96(%r8)
    add     $128, %r8
    dec     %rax
    jnz     .Lv_blk

    # ---------- Stage A: 4-double chunks ----------
.LstageA:
    mov     %rsi, %rax
    and     $15, %rax
    shr     $2, %rax            # ((n & 15) >> 2) chunks
    test    %rax, %rax
    jz      .LstageB
.La_blk:
    mov     %r8, %r9            # row i+1, same columns as the chunk at %r8
    add     %rbp, %r9
    SETK
    vmovupd (%r8), %ymm1
    test    %r11, %r11
    jz      .La_st
.La_k:
    vbroadcastsd (%r12), %ymm5
    vmulpd  (%r9), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    add     %r13, %r12
    add     %rbp, %r9
    dec     %r11
    jnz     .La_k
.La_st:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8)
    add     $32, %r8
    dec     %rax
    jnz     .La_blk

    # ---------- Stage B: scalar tail (< 4 columns) ----------
.LstageB:
    mov     %rsi, %rax
    and     $3, %rax            # n & 3 columns
    test    %rax, %rax
    jz      .Lnext
.Lb_col:
    vmovsd  (%r8), %xmm2        # accumulator starts with row i itself (unit diagonal)
    mov     %r8, %r9            # row i+1, same column
    add     %rbp, %r9
    SETK
    test    %r11, %r11
    jz      .Lb_st
.Lb_k:
    vmovsd  (%r9), %xmm3
    vmulsd  (%r12), %xmm3, %xmm3    # xmm3 = B(k,j) * A(k,i)
    vaddsd  %xmm3, %xmm2, %xmm2
    add     %r13, %r12
    add     %rbp, %r9
    dec     %r11
    jnz     .Lb_k
.Lb_st:
    vmulsd  %xmm0, %xmm2, %xmm2     # multiply by alpha exactly once
    vmovsd  %xmm2, (%r8)
    add     $8, %r8
    dec     %rax
    jnz     .Lb_col

.Lnext:
    add     %rbp, %rbx          # next row of B (B-stride 8n)
    add     %r13, %rcx          # advance A-column start: + 8m
    add     $8, %rcx            # ... plus 8 (i -> i+1)
    inc     %r10
    cmp     %rdi, %r10
    jl      .Louter

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
