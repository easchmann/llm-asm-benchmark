# gemm(long ni, long nj, long nk, double alpha, double beta,
#      double *C, const double *A, const double *B)
#
# System V AMD64: ni=rdi, nj=rsi, nk=rdx, C=rcx, A=r8, B=r9,
#                 alpha=xmm0, beta=xmm1
#
# Per row i of C:
#   C[i][j] *= beta, then C[i][j] += alpha * A[i][k] * B[k][j]
#   accumulated over k in increasing order.
#
# Vector part handles 4 columns at a time with AVX (256-bit, separate
# mul/add, no FMA); a scalar tail handles the remaining columns.

    .text
    .globl gemm
    .type  gemm, @function
gemm:
    push   %rbx                     # callee-saved

    # rbx = nj & ~3  ->  end of the vector part of each row
    mov    %rsi, %rbx
    and    $-4,  %rbx

    # ymm5 = beta broadcast to 4 double lanes (xmm1 stays intact)
    vbroadcastsd %xmm1, %ymm5

    # rdi = remaining rows of C
    # rsi = nj (constant), rdx = nk (constant)
    # rcx = current row of C, r8 = current row of A, r9 = B (constant)
.Lrow_loop:
    # ---- scale row of C by beta: vector part (4 columns per step) ----
    xor    %eax, %eax
.Lscale_vec:
    cmp    %rbx, %rax
    jae    .Lscale_scalar
    vmulpd (%rcx,%rax,8), %ymm5, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add    $4, %rax
    jmp    .Lscale_vec
.Lscale_scalar:
    cmp    %rsi, %rax
    jae    .Lscale_done
    vmulsd (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc    %rax
    jmp    .Lscale_scalar
.Lscale_done:

    # ---- update loop over k ----
    xor    %r11d, %r11d             # r11 = k (element index)
    mov    %r9,  %r10               # r10 = row k of B (starts at B)
.Lk_loop:
    cmp    %rdx, %r11
    jae    .Lk_done

    # s = alpha * A[i][k], broadcast to all 4 lanes
    vmulsd (%r8,%r11,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # vector part: C[i][j..j+3] += s * B[k][j..j+3]
    xor    %eax, %eax
.Lupd_vec:
    cmp    %rbx, %rax
    jae    .Lupd_scalar
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm2, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add    $4, %rax
    jmp    .Lupd_vec
.Lupd_scalar:
    cmp    %rsi, %rax
    jae    .Lk_next
    vmulsd (%r10,%rax,8), %xmm2, %xmm3
    vaddsd (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc    %rax
    jmp    .Lupd_scalar
.Lk_next:
    inc    %r11                     # k += 1 (r11 indexes elements, scale 8 in memory refs)
    lea    (%r10,%rsi,8), %r10      # advance B row by 8*nj bytes
    jmp    .Lk_loop
.Lk_done:

    # advance C row by 8*nj bytes and A row by 8*nk bytes
    lea    (%rcx,%rsi,8), %rcx
    lea    (%r8,%rdx,8),  %r8
    dec    %rdi
    jnz    .Lrow_loop

    pop    %rbx
    vzeroupper
    ret
    .size gemm, .-gemm
