# syrk: C = beta*tril(C) + alpha * A*A^T  (lower triangle only, row-major)
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX/AVX2 (no AVX-512).
#
# Per element, exactly the same operation sequence and rounding order as the
# reference C code is reproduced:
#   C[i][j] = beta*C[i][j]
#   then for k = 0..m-1:  C[i][j] += (alpha*A[i][k]) * A[j][k]

    .text
    .globl  syrk
    .type   syrk, @function
    .p2align 4
syrk:
    push    %rbx
    push    %rbp
    push    %r13
    push    %r14
    push    %r15

    # ---- load arguments ----
    mov     %rdi, %rbp              # rbp = n
    mov     %rsi, %r9               # r9  = m (k-loop counter, reset every row)
    mov     %rdx, %r10              # r10 = C base (later: current row of C)
    mov     %rcx, %rdx              # rdx = A base

    vbroadcastsd %xmm0, %ymm15    # ymm15 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm14    # ymm14 = beta  (all lanes)

    # ---- precompute byte strides ----
    mov     %r9, %r13
    shl     $3, %r13                # r13 = 8*m   (one row of A, in bytes)
    mov     %r13, %r14
    add     %r13, %r14              # r14 = 16*m  (two rows)
    lea     (%r14,%r13), %r15       # r15 = 24*m  (three rows)

    xor     %r11, %r11              # r11 = 8*i*m (byte offset of row i in A)
    xor     %ebx, %ebx              # rbx = i

.Li_loop:
    lea     1(%rbx), %rax           # rax = i+1 (elements in lower part of row i)

    # ================= scale C[i][0..i] by beta =================
    mov     %r10, %rdi              # rdi = &C[i][0]
    mov     %rax, %rcx
    shr     $2, %rcx                # number of 4-lane blocks
    mov     %rax, %rsi
    and     $3, %rsi                # scalar remainder
    test    %rcx, %rcx
    je      .Ls_tail_chk
.Ls_vec:
    vmulpd  (%rdi), %ymm14, %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rcx
    jne     .Ls_vec
.Ls_tail_chk:
    test    %rsi, %rsi
    je      .Lk_init
.Ls_tail:
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rsi
    jne     .Ls_tail

    # ================= rank-1 update for each k =================
.Lk_init:
    mov     %r13, %r9               # restore k counter for this row: m steps
    shr     $3, %r9                 # r9 = m
    mov     %r11, %r8               # r8 = walking pointer to A[i][k]
    add     %rdx, %r8               #    = A + 8*i*m
.Lk_loop:
    mov     %r8, %rcx               # rcx = A + 8*i*m + 8*k  (pointer to A[j][k], j=0)
    vbroadcastsd (%r8), %ymm1
    add     $8, %r8
    vmulpd  %ymm15, %ymm1, %ymm1    # ymm1 = alpha * A[i][k]  (all lanes)
    sub     %r11, %rcx              # rcx = A + 8*k  (base for A[j][k], j = 0)

    mov     %rbx, %rax
    inc     %rax
    shr     $2, %rax                # number of 4-lane blocks
    mov     %r10, %rdi              # rdi = &C[i][0]
    test    %rax, %rax
    je      .Lj_tail_chk
.Lj_vec:
    # gather A[j..j+3][k] (rows of A, stride m) into ymm0
    vmovsd    (%rcx), %xmm0
    vmovsd    (%rcx,%r13), %xmm2
    vmovsd    (%rcx,%r14), %xmm3
    vmovsd    (%rcx,%r15), %xmm4
    vunpcklpd %xmm2, %xmm0, %xmm0   # (A[j][k],   A[j+1][k])
    vunpcklpd %xmm4, %xmm3, %xmm3   # (A[j+2][k], A[j+3][k])
    vinsertf128 $1, %xmm3, %ymm0, %ymm0
    vmulpd    %ymm1, %ymm0, %ymm0   # alpha*A[i][k]*A[j..j+3][k]
    vmovupd   (%rdi), %ymm2
    vaddpd    %ymm0, %ymm2, %ymm2
    vmovupd   %ymm2, (%rdi)
    lea     (%rcx,%r14,2), %rcx     # advance A by 4 rows (32*m bytes)
    add     $32, %rdi
    dec     %rax
    jne     .Lj_vec
.Lj_tail_chk:
    mov     %rbx, %rax
    inc     %rax
    and     $3, %rax                # scalar remainder
    test    %rax, %rax
    je      .Lk_next
.Lj_tail:
    vmovsd  (%rdi), %xmm0
    vmulsd  (%rcx), %xmm1, %xmm2    # x2 = (alpha*A[i][k]) * A[j][k]
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     %r13, %rcx              # next row of A (8*m bytes)
    add     $8, %rdi
    dec     %rax
    jne     .Lj_tail
.Lk_next:
    dec     %r9
    jne     .Lk_loop

    # ---- advance to next row i ----
    lea     (%r10,%rbp,8), %r10     # C row base += 8*n
    add     %r13, %r11              # A row offset += 8*m
    inc     %rbx
    cmp     %rbp, %rbx
    jb      .Li_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbp
    pop     %rbx
    ret

    .size syrk, .-syrk
