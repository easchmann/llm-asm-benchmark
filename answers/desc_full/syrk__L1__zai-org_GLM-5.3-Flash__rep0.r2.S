# =============================================================================
# syrk.S
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V argument registers:
#   %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta, %rdx = C, %rcx = A
#
#   C (n x n) and A (n x m), row-major.
#   For j <= i:
#       C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]
#   Entries with j > i are left untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).
# AVX (256-bit) only - no AVX-512, no function calls.
#
# Register map:
#   %rbx  n                %rbp  m            %r12  A base       %r13  C base
#   %r14  i (row index)    %r15  &A[i][0]
#   %r8   jbase = &A[4t][0] for tile t; advances 4 rows per tile and
#         1 row per single column (kept in sync with the column index j)
#   %r10  &C[i][jcur]
#   %r11 %rdi %r9  %rsi    four column cursors (rows j+0 .. j+3) in a tile
#   %rax %rcx              scratch (pa = moving pointer into row i of A, counters)
#   %ymm0..%ymm3           dot-product accumulators for a 4-column tile
#   %ymm4 %ymm5 %xmm6      temporaries
#   stack: 0(alpha) 8(beta) 16(tail pointer into row i of A)
#
# Row i is processed in tiles of 4 columns (j = 0 .. ) followed by up to 3
# single columns, which always include the diagonal element j = i.  The four
# cursors are re-derived from jbase at the start of every tile, so each column
# is always paired with its own row of A.  The cursor of a column sweep ends
# exactly one row further, which is how the j-base is advanced.
# =============================================================================

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp               # keeps %rsp 16-byte aligned

    vmovsd  %xmm0, (%rsp)           # alpha
    vmovsd  %xmm1, 8(%rsp)          # beta

    mov     %rdi, %rbx              # n
    mov     %rsi, %rbp              # m
    mov     %rdx, %r13              # C base      (5th argument, integer reg 3)
    mov     %rcx, %r12              # A base      (6th argument, integer reg 4)
    xor     %r14, %r14              # i = 0

.Lrow_loop:
    cmp     %rbx, %r14              # i < n ?
    jge     .Ldone

    # ---- r15 = &A[i][0] ----
    mov     %r14, %rax
    imul    %rbp, %rax
    lea     (%r12,%rax,8), %r15

    # ---- r10 = &C[i][0] ----
    mov     %r14, %rax
    imul    %rbx, %rax
    lea     (%r13,%rax,8), %r10

    # ---- j-base: &A[j][0] where j is the next column to process ----
    mov     %r12, %r8

    # ---- number of full 4-column tiles in row i ----
    lea     1(%r14), %rdx           # i+1 columns total
    shr     $2, %rdx                # floor((i+1)/4) tiles

.Ltile_loop:
    test    %rdx, %rdx
    jz      .Lsingles
    dec     %rdx

    # ---- cursors for columns j+0..j+3 = rows j+0 .. j+3 of A ----
    mov     %r8,  %r11              # cursor for column j+0
    lea     (%r8, %rbp,8), %rdi     # cursor for column j+1
    lea     (%rdi,%rbp,8), %r9      # cursor for column j+2
    lea     (%r9, %rbp,8), %rsi     # cursor for column j+3

    vpxor   %ymm0, %ymm0, %ymm0     # acc for column j+0
    vpxor   %ymm1, %ymm1, %ymm1     # acc for column j+1
    vpxor   %ymm2, %ymm2, %ymm2     # acc for column j+2
    vpxor   %ymm3, %ymm3, %ymm3

    mov     %r15, %rax              # pa = &A[i][0]
    mov     %rbp, %rcx
    shr     $2, %rcx                # number of 4-element k blocks
    jz      .Ltile_vecdone
.Ltile_vec:
    vmovupd (%rax), %ymm4           # a = A[i][k..k+3]
    add     $32, %rax
    vmulpd  (%r11), %ymm4, %ymm5    # a * A[j+0][k..k+3]
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  (%rdi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  (%r9),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rsi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $32, %r11
    add     $32, %rdi
    add     $32, %r9
    add     $32, %rsi
    dec     %rcx
    jnz     .Ltile_vec

.Ltile_vecdone:
    mov     %rax, 16(%rsp)          # pa for the scalar k-tail (row i)

    # ---- scalar tail (m & 3 remaining k values) for each of the 4 columns ----
.Ltile_tail0:
    mov     16(%rsp), %rax
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_tail1
.Ltt0:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r11), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    add     $8, %rax
    add     $8, %r11
    dec     %rcx
    jnz     .Ltt0
.Ltile_tail1:
    mov     16(%rsp), %rax
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_tail2
.Ltt1:
    vmovsd  (%rax), %xmm6
    vmulsd  (%rdi), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    add     $8, %rax
    add     $8, %rdi
    dec     %rcx
    jnz     .Ltt1
.Ltile_tail2:
    mov     16(%rsp), %rax
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_tail3
.Ltt2:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r9), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    add     $8, %rax
    add     $8, %r9
    dec     %rcx
    jnz     .Ltt2
.Ltile_tail3:
    mov     16(%rsp), %rax
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_upd
.Ltt3:
    vmovsd  (%rax), %xmm6
    vmulsd  (%rsi), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    add     $8, %rax
    add     $8, %rsi
    dec     %rcx
    jnz     .Ltt3

    # ---- horizontal sums and C updates: C[i][j+t] = alpha*dot + beta*C[i][j+t]
.Ltile_upd:
    vextractf128 $1, %ymm0, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  (%rsp), %xmm0, %xmm0        # * alpha
    vmovsd  (%r10), %xmm6
    vmulsd  8(%rsp), %xmm6, %xmm6       # * beta
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)

    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vmulsd  (%rsp), %xmm1, %xmm1
    vmovsd  8(%r10), %xmm6
    vmulsd  8(%rsp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r10)

    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm6       # reload after the (wrong) 128-bit add
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vmulsd  (%rsp), %xmm2, %xmm2
    vmovsd  16(%r10), %xmm6
    vmulsd  8(%rsp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r10)

    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vmulsd  (%rsp), %xmm3, %xmm3
    vmovsd  24(%r10), %xmm6
    vmulsd  8(%rsp), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r10)

    add     $32, %r10               # advance C pointer by 4 doubles

    # ---- advance j-base by 4 rows of A (4 * m * 8 bytes) ----
    mov     %rbp, %rax
    shl     $5, %rax                # 4 * m * 8
    add     %rax, %r8
    jmp     .Ltile_loop

    # ---- remaining columns (up to 3, always including j = i) ----
.Lsingles:
    lea     1(%r14), %rdx
    and     $3, %rdx                # singles remaining for this row
.Lsingle_loop:
    test    %rdx, %rdx
    jz      .Lnext_row
    dec     %rdx

    vpxor   %ymm0, %ymm0, %ymm0
    mov     %r8, %r11               # cursor = row j of A
    mov     %r15, %rax              # pa = &A[i][0]
    mov     %rbp, %rcx
    shr     $2, %rcx
    jz      .Lsingle_fix
.Lsingle_k:
    vmovupd (%rax), %ymm4           # a = A[i][k..k+3]
    add     $32, %rax
    vmulpd  (%r11), %ymm4, %ymm5    # a * A[j][k..k+3]
    vaddpd  %ymm5, %ymm0, %ymm0
    add     $32, %r11
    dec     %rcx
    jnz     .Lsingle_k
.Lsingle_fix:
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Lsingle_upd
.Lsingle_l:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r11), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    add     $8, %rax
    add     $8, %r11
    dec     %rcx
    jnz     .Lsingle_l
.Lsingle_upd:
    vextractf128 $1, %ymm0, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  (%rsp), %xmm0, %xmm0        # * alpha
    vmovsd  (%r10), %xmm6
    vmulsd  8(%rsp), %xmm6, %xmm6       # * beta
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10)
    add     $8, %r10
    mov     %r11, %r8               # the sweep ended exactly on row j+1
    jmp     .Lsingle_loop

.Lnext_row:
    inc     %r14                    # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   syrk, . - syrk
    .section .note.GNU-stack,"",@progbits
