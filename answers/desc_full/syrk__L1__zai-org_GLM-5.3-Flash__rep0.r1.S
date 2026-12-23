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
#   %r10  &C[i][jcur]      %r11 %rdi %r9 %r8  four moving row cursors (rows j..j+3)
#   %rax %rcx %rsi %rdx    scratch (pa = moving pointer into row i of A)
#   %ymm0..%ymm3           dot-product accumulators for a 4-column tile
#   %ymm4 %ymm5 %xmm6      temporaries
#
# Row i is processed in tiles of 4 columns (j = 0 .. ) followed by up to 3
# single-column "tail" columns, which always include the diagonal element j = i.
# The 4-wide tile uses row cursors that, after a full sweep of row r, land
# exactly on the start of row r+1, so they are simply reused by the next tile.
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
    mov     %rdx, %r13              # C base      (3rd integer argument)
    mov     %rcx, %r12              # A base      (4th integer argument)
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

    # ---- row cursors at rows 0..3 of A ----
    mov     %r12, %r11              # cursor for row j+0
    lea     (%r12,%rbp,8), %rdi     # cursor for row j+1
    lea     (%rdi,%rbp,8), %r9      # cursor for row j+2
    lea     (%r9, %rbp,8), %r8      # cursor for row j+3

    # ---- number of full 4-column tiles in row i ----
    lea     1(%r14), %rdx           # i+1 columns
    shr     $2, %rdx                # floor((i+1)/4) tiles

.Ltile_loop:
    test    %rdx, %rdx
    jz      .Lsingles
    dec     %rdx

    vpxor   %ymm0, %ymm0, %ymm0     # acc for column j+0
    vpxor   %ymm1, %ymm1, %ymm1     # acc for column j+1
    vpxor   %ymm2, %ymm2, %ymm2     # acc for column j+2
    vpxor   %ymm3, %ymm3, %ymm3     # acc for column j+3

    mov     %r15, %rax              # pa = &A[i][0]
    mov     %rbp, %rcx
    shr     $2, %rcx                # number of 4-element k blocks
    test    %rcx, %rcx
    jz      .Ltile_fix0
.Ltile_k:
    vmovupd (%rax), %ymm4           # a = A[i][k..k+3]
    add     $32, %rax
    vmulpd  (%r11), %ymm4, %ymm5    # a * A[j+0][k..k+3]
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  (%rdi), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  (%r9),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%r8),  %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $32, %r11
    add     $32, %rdi
    add     $32, %r9
    add     $32, %r8
    dec     %rcx
    jnz     .Ltile_k

    # ---- scalar tail (m & 3 remaining k values) for each of the 4 columns ----
.Ltile_fix0:
    mov     %rax, %rsi              # pa at tail start (=&A[i][m & ~3])
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_fix1
.Ltile_l0:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r11), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    add     $8, %rax
    add     $8, %r11
    dec     %rcx
    jnz     .Ltile_l0
.Ltile_fix1:
    mov     %rsi, %rax
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_fix2
.Ltile_l1:
    vmovsd  (%rax), %xmm6
    vmulsd  (%rdi), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm1
    add     $8, %rax
    add     $8, %rdi
    dec     %rcx
    jnz     .Ltile_l1
.Ltile_fix2:
    mov     %rsi, %rax
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_fix3
.Ltile_l2:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r9), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    add     $8, %rax
    add     $8, %r9
    dec     %rcx
    jnz     .Ltile_l2
.Ltile_fix3:
    mov     %rsi, %rax
    mov     %rbp, %rcx
    and     $3, %rcx
    jz      .Ltile_upd
.Ltile_l3:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    add     $8, %rax
    add     $8, %r8
    dec     %rcx
    jnz     .Ltile_l3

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
    jmp     .Lsingle_loop

.Lnext_row:
    inc     %r14                    # i++
    jmp     .Lrow_loop

.Ldone:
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
