# gemm — void gemm(long ni, long nj, long nk, double alpha, double beta,
#                  double *C, const double *A, const double *B)
#
# C[i][j] <- beta*C[i][j], then for k = 0..nk-1:
#   C[i][j] <- C[i][j] + alpha*A[i][k]*B[k][j]
# for every row i of C. All matrices row-major, doubles.
#
# AVX (256-bit), no FMA: separate multiply and add.

    .text
    .p2align 4
    .globl gemm
    .type  gemm, @function
gemm:
    push %rbx
    push %r12

    # System V args: ni=rdi nj=rsi nk=rdx C=rcx A=r8 B=r9 alpha=xmm0 beta=xmm1
    mov    %rsi, %r12              # r12 = nj
    mov    %rsi, %rbx
    and    $-4, %rbx               # rbx = nj & -4 (end of vector part)
    vbroadcastsd %xmm1, %ymm5       # ymm5 = beta spread over 4 lanes

    # rcx = C row ptr, r8 = A row ptr, r9 = B base
    # rdi = rows remaining, rdx = nk
.row_loop:
    # ---- scale row of C by beta: vector part ----
    xor    %eax, %eax              # rax = j
.beta_vec:
    cmp    %rbx, %rax
    jae    .beta_scalar
    vmulpd (%rcx,%rax,8), %ymm5, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add    $4, %rax
    jmp    .beta_vec
.beta_scalar:
    cmp    %r12, %rax
    jae    .beta_done
    vmulsd (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc    %rax
    jmp    .beta_scalar
.beta_done:

    # ---- accumulate alpha*A[i][k]*B[k][j] ----
    mov    %r9, %r10               # r10 = row k of B
    xor    %r11d, %r11d            # r11 = k
.k_loop:
    cmp    %rdx, %r11              # k < nk ?
    jae    .k_done
    vmulsd (%r8,%r11,8), %xmm0, %xmm2   # s = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2           # ymm2 = s in all 4 lanes

    xor    %eax, %eax              # rax = j
.j_vec:
    cmp    %rbx, %rax
    jae    .j_scalar
    vmulpd (%r10,%rax,8), %ymm2, %ymm3
    vaddpd (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    add    $4, %rax
    jmp    .j_vec
.j_scalar:
    cmp    %r12, %rax
    jae    .j_next
    vmulsd (%r10,%rax,8), %xmm2, %xmm3
    vaddsd (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rcx,%rax,8)
    inc    %rax
    jmp    .j_scalar
.j_next:
    lea    (%r10,%r12,8), %r10     # next row of B (+8*nj)
    inc    %r11
    jmp    .k_loop
.k_done:
    lea    (%rcx,%r12,8), %rcx     # next row of C (+8*nj)
    lea    (%r8,%rdx,8), %r8       # next row of A (+8*nk)
    dec    %rdi
    jnz    .row_loop

    pop    %r12
    pop    %rbx
    vzeroupper
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
