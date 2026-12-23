    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save alpha and beta
    vmovsd  %xmm0, -8(%rbp)
    vmovsd  %xmm1, -16(%rbp)

    # r10 = nj
    mov     %rsi, %r10

    # r11 = nk
    mov     %rdx, %r11

    # Outer loop over i (0..ni-1)
    movq    $0, %r12          # r12 = i
.Li_loop:
    cmp     %rdi, %r12
    jge     .Ldone

    # Process each row i
    mov     %rcx, %r13        # r13 = &C[i * nj]  (base for this row)
    xor     %r14, %r14        # r14 = j
    movsd   -16(%rbp), %xmm2  # beta
    vbroadcastsd %xmm2, %ymm2 # ymm2 = [beta, beta, ...]

.Lj_beta:
    cmp     %r10, %r14
    jge     .Lbeta_done
    # Vectorized beta multiply: process 4 doubles at a time
    mov     %r14, %r15
    add     $4, %r15
    cmp     %r10, %r15
    jg      .Lbeta_scalar

    vmovupd (%r13,%r14,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r14,8)
    add     $4, %r14
    jmp     .Lj_beta

.Lbeta_scalar:
    # Handle remaining elements (0-3 remaining)
    cmp     %r10, %r14
    jge     .Lbeta_done
.Lbeta_scalar_loop:
    movsd   (%r13,%r14,8), %xmm3
    mulsd   -16(%rbp), %xmm3
    movsd   %xmm3, (%r13,%r14,8)
    inc     %r14
    cmp     %r10, %r14
    jl      .Lbeta_scalar_loop

.Lbeta_done:
    # Now do the alpha * A * B update for row i
    # For each k: C[i, j] += alpha * A[i,k] * B[k,j] for all j
    xor     %r15, %r15        # r15 = k
.Lk_loop:
    cmp     %r11, %r15
    jge     .Lk_done

    # Load alpha * A[i,k] as scalar
    mov     %r8, %rax         # base of A
    imul    %r11, %r12        # r12 * nk -> offset (but careful: r12 is i, we need i*nk)
    # Actually we need to recompute properly
    # Instead: compute address = A + i*nk + k
    mov     %r12, %rbx        # rbx = i
    imul    %r11, %rbx        # rbx = i*nk
    add     %r15, %rbx        # rbx = i*nk + k
    vmovsd  (%r8,%rbx,8), %xmm4  # A[i,k]
    vmovsd  -8(%rbp), %xmm5  # alpha
    vmulsd  %xmm4, %xmm5, %xmm4  # alpha * A[i,k]
    vbroadcastsd %xmm4, %ymm4    # ymm4 = [alpha*A[i,k], ...]

    # Now update C row: C[i,j] += (alpha*A[i,k]) * B[k,j] for all j
    xor     %r14, %r14        # j = 0
    # Address for B row k: B + k*nj
    mov     %r15, %rbx
    imul    %r10, %rbx        # rbx = k*nj
    add     %r9, %rbx         # rbx = &B[k*nj]

.Lj_accum:
    cmp     %r10, %r14
    jge     .Lj_accum_done

    # Vectorized: process 4 at a time
    mov     %r14, %rcx
    add     $4, %rcx
    cmp     %r10, %rcx
    jg      .Lj_accum_scalar

    vmovupd (%r13,%r14,8), %ymm0      # C[i, j:j+3]
    vmovupd (%rbx,%r14,8), %ymm1      # B[k, j:j+3]
    vmulpd  %ymm4, %ymm1, %ymm1       # alpha*A[i,k] * B[k,j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r14,8)
    add     $4, %r14
    jmp     .Lj_accum

.Lj_accum_scalar:
    cmp     %r10, %r14
    jge     .Lj_accum_done
.Lj_accum_scalar_loop:
    vmovsd  (%r13,%r14,8), %xmm0
    vmovsd  (%rbx,%r14,8), %xmm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r14,8)
    inc     %r14
    cmp     %r10, %r14
    jl      .Lj_accum_scalar_loop

.Lj_accum_done:
    inc     %r15
    jmp     .Lk_loop

.Lk_done:
    # Move to next row of C: advance rcx by nj
    mov     %r10, %rax
    shl     $3, %rax          # *8 for double
    add     %rax, %rcx
    inc     %r12
    jmp     .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   gemm, .-gemm
