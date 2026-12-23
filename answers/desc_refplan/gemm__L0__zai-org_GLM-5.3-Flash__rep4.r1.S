# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
#                 alpha=xmm0, beta=xmm1
#
# Register usage:
#   rdi : remaining rows of C
#   rsi : nj (column count, unchanged)
#   rdx : nk (unchanged)
#   rcx : current row of C (advances by 8*nj bytes per row)
#   r8  : current row of A (advances by 8*nk bytes per row)
#   r9  : 8*nj (byte stride of a C / B row)
#   rbp : base pointer of B (callee-saved)
#   r10 : current row of B (reset to rbp at the start of each row,
#         advances by 8*nj bytes per k)
#   rax : column index j
#   r11 : k index
#   rbx : nj & -4 (length of the vector part over columns), callee-saved
#   ymm5: beta broadcast to 4 lanes
#   ymm2: broadcast of alpha * A[i][k]
#   ymm3, ymm4 : temporaries
#
# Uses only AVX / AVX2 (no AVX-512, no FMA, no calls).

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbx
    push    %rbp

    mov     %r9, %rbp                # rbp = base of B
    vbroadcastsd %xmm1, %ymm5        # ymm5 = beta,beta,beta,beta
    mov     %rsi, %rbx               # rbx = nj
    and     $-4, %rbx                # rbx = nj & -4 (vector column part)
    lea     (,%rsi,8), %r9           # r9 = 8*nj (row byte stride)
    mov     %r9, %r10                # r10 = row 0 of B

.Lrow_loop:                          # ---- row i of C ----
    # --- C[i][j] *= beta for all j ---
    xor     %eax, %eax
.Lscale_vec:
    cmp     %rbx, %rax
    jae     .Lscale_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lscale_vec
.Lscale_scalar:
    cmp     %rsi, %rax
    jae     .Lk_loop
.Lscale_s_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulpd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lscale_s_loop

.Lk_loop:                            # ---- k loop ----
    xor     %r11d, %r11d
.Lk:
    cmp     %rdx, %r11
    jae     .Lk_done

    # s = alpha * A[i][k]; broadcast to ymm2
    vmovsd  (%r8,%r11,8), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xor     %eax, %eax
.Lupd_vec:
    cmp     %rbx, %rax
    jae     .Lupd_scalar
    vmovupd (%r10,%rax,8), %ymm4      # B[k][j..j+3]
    vmulpd  %ymm2, %ymm4, %ymm4       # s * B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3      # C[i][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lupd_vec
.Lupd_scalar:
    cmp     %rsi, %rax
    jae     .Lk_next
.Lupd_s_loop:
    vmovsd  (%r10,%rax,8), %xmm4      # B[k][j]
    vmulpd  %xmm2, %xmm4, %xmm4       # s * B[k][j]
    vmovsd  (%rcx,%rax,8), %xmm3      # C[i][j]
    vaddpd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jb      .Lupd_s_loop

.Lk_next:
    add     %r9, %r10                 # next row of B
    inc     %r11
    jmp     .Lk

.Lk_done:
    add     %r9, %rcx                 # next row of C
    lea     (%r8,%rdx,8), %r8         # next row of A (byte offset 8*nk)
    mov     %rbp, %r10                # reset B row pointer for the next row
    dec     %rdi
    jne     .Lrow_loop

    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   gemm, .-gemm
