# =============================================================================
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Row-major GEMM evaluated row by row, in exactly the order required:
#
#   for every row i of C:
#       for all j:        C[i][j] <- beta * C[i][j]
#       for k = 0..nk-1:
#           for all j:    C[i][j] <- C[i][j] + alpha * A[i][k] * B[k][j]
#
# Entry state (System V AMD64, Linux):
#   ni -> rdi    nj -> rsi    nk -> rdx
#   alpha -> xmm0    beta -> xmm1
#   C -> rcx    A -> r8    B -> r9
#
# Layout: A is ni x nk, B is nk x nj, C is ni x nj, element (i,j) at i*c+j.
#
# Notes:
#   * Uses only SSE2/AVX instructions (no AVX-512, no FMA3, no calls).
#   * Work proceeds in column blocks of the C row (16/8/4/2/1 wide). For each
#     block the beta scaling is folded into the accumulator initialisation and
#     one k-pass adds alpha*A[i][k]*B[k][*] to every element of the block.
#     Each element therefore experiences the identical rounded mul/add
#     sequence, with operands in the same order, as the scalar formulation
#     above ((alpha*A[i][k] rounded) * B[k][j] rounded, added to the running
#     value) - results are bit-identical to it, also for NaN/Inf/signed zeros.
#   * A[i][k] is broadcast with VBROADCASTSD, which reads exactly 8 bytes and
#     puts the value into ALL four lanes of YMM. (VMOVDDUP with a YMM
#     destination is NOT usable here: its memory form reads 32 bytes and
#     fills the upper two lanes from A[i][k+2], which would corrupt lanes
#     2,3 of every block and can also run past the end of A.) The xmm,m64
#     form of VMOVDDUP used in the 2-column tail is fine (8-byte read).
#   * All sizes come from the runtime arguments; no value is assumed.
#     (ni, nj, nk >= 1 per the specification; 0 is also handled gracefully.)
# =============================================================================

    .text
    .p2align 4
    .globl gemm
    .type  gemm, @function
gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    sub     $32, %rsp

    vmovsd  %xmm0, (%rsp)              # save alpha
    vmovsd  %xmm1, 8(%rsp)             # save beta
    vbroadcastsd (%rsp), %ymm15        # alpha in every lane of ymm15
    vbroadcastsd 8(%rsp), %ymm14       # beta  in every lane of ymm14
    add     $32, %rsp

    mov     %rsi, %rbx                 # rbx = nj (row length of C and B)
    mov     %rdx, %rbp                 # rbp = nk (row length of A)
    mov     %rcx, %r12                 # r12 = current C row start
    mov     %r8,  %r13                 # r13 = current A row start
    mov     %r9,  %r14                 # r14 = B base pointer

    test    %rdi, %rdi
    jz      .Ldone                     # (defensive: ni == 0)

.Lrow:                                 # ============ one row of C ============
    mov     %r12, %rax                 # rax = cursor in C row (column c)
    mov     %r14, %r9                  # r9  = matching column c in B
    mov     %rbx, %rcx                 # rcx = columns remaining in this row

.Lc16:                                 # ---- 16 columns, 4 accumulators ----
    cmp     $16, %rcx
    jb      .Lc8
    vmulpd  (%rax), %ymm14, %ymm1      # acc0 = beta * C[c+0..3]
    vmulpd  32(%rax), %ymm14, %ymm4    # acc1 = beta * C[c+4..7]
    vmulpd  64(%rax), %ymm14, %ymm5    # acc2 = beta * C[c+8..11]
    vmulpd  96(%rax), %ymm14, %ymm6    # acc3 = beta * C[c+12..15]
    mov     %r9,  %r11                 # r11 = &B[0][c]
    mov     %r13, %r10                 # r10 = &A[i][0]
    mov     %rbp, %rsi                 # rsi = k counter
    test    %rsi, %rsi
    jz      .Lst16
.Lk16:
    vbroadcastsd (%r10), %ymm2         # A[i][k] into every lane (8-byte read)
    vmulpd  %ymm2, %ymm15, %ymm2       # s = alpha * A[i][k]
    vmulpd  (%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1        # acc0 += s * B[k][c+0..3]
    vmulpd  32(%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  64(%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  96(%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    add     $8, %r10                   # A: next k
    lea     (%r11,%rbx,8), %r11        # B: next k row, same columns
    dec     %rsi
    jnz     .Lk16
.Lst16:
    vmovupd %ymm1, (%rax)
    vmovupd %ymm4, 32(%rax)
    vmovupd %ymm5, 64(%rax)
    vmovupd %ymm6, 96(%rax)
    add     $128, %rax
    add     $128, %r9
    sub     $16, %rcx
    jmp     .Lc16

.Lc8:                                  # ---- 8 columns, 2 accumulators ----
    cmp     $8, %rcx
    jb      .Lc4
    vmulpd  (%rax), %ymm14, %ymm1
    vmulpd  32(%rax), %ymm14, %ymm4
    mov     %r9,  %r11
    mov     %r13, %r10
    mov     %rbp, %rsi
    test    %rsi, %rsi
    jz      .Lst8
.Lk8:
    vbroadcastsd (%r10), %ymm2         # A[i][k] into every lane (8-byte read)
    vmulpd  %ymm2, %ymm15, %ymm2
    vmulpd  (%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  32(%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    add     $8, %r10
    lea     (%r11,%rbx,8), %r11
    dec     %rsi
    jnz     .Lk8
.Lst8:
    vmovupd %ymm1, (%rax)
    vmovupd %ymm4, 32(%rax)
    add     $64, %rax
    add     $64, %r9
    sub     $8, %rcx
    jmp     .Lc8

.Lc4:                                  # ---- 4 columns, 1 accumulator ----
    cmp     $4, %rcx
    jb      .Lt2
    vmulpd  (%rax), %ymm14, %ymm1
    mov     %r9,  %r11
    mov     %r13, %r10
    mov     %rbp, %rsi
    test    %rsi, %rsi
    jz      .Lst4
.Lk4:
    vbroadcastsd (%r10), %ymm2         # A[i][k] into every lane (8-byte read)
    vmulpd  %ymm2, %ymm15, %ymm2
    vmulpd  (%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %r10
    lea     (%r11,%rbx,8), %r11
    dec     %rsi
    jnz     .Lk4
.Lst4:
    vmovupd %ymm1, (%rax)
    add     $32, %rax
    add     $32, %r9
    sub     $4, %rcx
    jmp     .Lc4

.Lt2:                                  # ---- last 2 columns ----
    cmp     $2, %rcx
    jb      .Lt1
    vmulpd  (%rax), %xmm14, %xmm1
    mov     %r9,  %r11
    mov     %r13, %r10
    mov     %rbp, %rsi
    test    %rsi, %rsi
    jz      .Lst2
.Lk2:
    vmovddup (%r10), %xmm2             # xmm,m64 form: reads 8 bytes, duplicates
    vmulpd  %xmm2, %xmm15, %xmm2
    vmulpd  (%r11), %xmm2, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    add     $8, %r10
    lea     (%r11,%rbx,8), %r11
    dec     %rsi
    jnz     .Lk2
.Lst2:
    vmovupd %xmm1, (%rax)
    add     $16, %rax
    add     $16, %r9
    sub     $2, %rcx

.Lt1:                                  # ---- final single column ----
    test    %rcx, %rcx
    jz      .Lrownxt
    vmulsd  (%rax), %xmm14, %xmm1      # acc = beta * C[i][j]
    mov     %r9,  %r11                 # r11 = &B[0][j]
    mov     %r13, %r10                 # r10 = &A[i][0]
    mov     %rbp, %rsi
    test    %rsi, %rsi
    jz      .Lst1
.Lk1:
    vmulsd  (%r10), %xmm15, %xmm2      # s = alpha * A[i][k]
    vmulsd  (%r11), %xmm2, %xmm3       # t = s * B[k][j]
    vaddsd  %xmm3, %xmm1, %xmm1
    add     $8, %r10
    lea     (%r11,%rbx,8), %r11
    dec     %rsi
    jnz     .Lk1
.Lst1:
    vmovsd  %xmm1, (%rax)

.Lrownxt:
    lea     (%r12,%rbx,8), %r12        # advance to next C row
    lea     (%r13,%rbp,8), %r13        # advance to next A row
    dec     %rdi
    jnz     .Lrow

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
