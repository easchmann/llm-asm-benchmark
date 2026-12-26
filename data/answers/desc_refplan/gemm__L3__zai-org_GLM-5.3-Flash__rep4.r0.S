# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
# Row-major, GNU assembler, AT&T syntax, AVX (256-bit, no FMA needed).

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    # ni=%rdi  nj=%rsi  nk=%rdx  alpha=%xmm0  beta=%xmm1
    # C=%rcx   A=%r8    B=%r9
    push    %rbx
    push    %r12
    push    %r13

    # rbx = nj & -4  (end of the 4-wide vector part over columns)
    mov     %rsi, %rbx
    and     $-4, %rbx
    # r12 = 8*nj  (row stride of C and B)
    lea     (,%rsi,8), %r12
    # r13 = 8*nk  (row stride of A)
    lea     (,%rdx,8), %r13
    # ymm5 = beta broadcast to 4 lanes
    vbroadcastsd %xmm1, %ymm5

.Lrow:                          # for each row i of C
    # ---- scale C row by beta ----
    xor     %eax, %eax          # j = 0
.Lscale_vec:
    cmp     %rbx, %rax
    jae     .Lscale_scal
    vmulpd  (%rcx,%rax,8), %ymm5, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lscale_vec
.Lscale_scal:
    cmp     %rsi, %rax          # j < nj ?
    jae     .Lscale_done
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lscale_scal
.Lscale_done:

    # ---- accumulate alpha * A[i][k] * B[k][*] into C row ----
    xor     %r11d, %r11d        # k = 0
    mov     %r9, %r10           # r10 = row k of B
.Lk:
    cmp     %rdx, %r11          # k < nk ?
    jae     .Lk_end

    # s = alpha * A[i][k], broadcast to ymm2
    vmulsd  (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    xor     %eax, %eax          # j = 0
.Lk_vec:
    cmp     %rbx, %rax
    jae     .Lk_scal
    vmulpd  (%r10,%rax,8), %ymm2, %ymm4     # ymm4 = s * B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm3            # ymm3 = C[i][j..j+3]
    vaddpd  %ymm4, %ymm3, %ymm3             # ymm3 += ymm4
    vmovupd %ymm3, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lk_vec
.Lk_scal:
    cmp     %rsi, %rax          # remaining columns
    jae     .Lk_next
    vmulsd  (%r10,%rax,8), %xmm2, %xmm3     # s * B[k][j]
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3     # += C[i][j]
    vmovsd  %xmm3, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lk_scal
.Lk_next:
    inc     %r11
    add     %r12, %r10          # advance to row k+1 of B
    jmp     .Lk
.Lk_end:
    add     %r12, %rcx          # advance C row
    add     %r13, %r8           # advance A row
    dec     %rdi
    jnz     .Lrow

    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size   gemm, .-gemm
