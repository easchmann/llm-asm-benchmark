# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C,  r8 = A,  r9 = B
#
# Computes C = alpha * (A * B) + beta * C, all matrices row-major,
# element (i,j) of a matrix with c columns at index i*c + j.
#
# Uses AVX2 (no AVX-512, no FMA). Vectorizes over the nj (column)
# dimension 4 doubles at a time, with a scalar remainder loop.

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Broadcast alpha / beta into all four lanes.
    vbroadcastsd    %xmm0, %ymm14       # ymm14 = {alpha x 4}
    vbroadcastsd    %xmm1, %ymm15       # ymm15 = {beta  x 4}

    # Row stride of B and C in bytes.
    mov     %rsi, %rbp
    shl     $3, %rbp                    # rbp = nj * 8

    xor     %r10, %r10                  # i = 0
.Li_loop:
    cmp     %rdi, %r10
    jge     .Li_done

    # Row pointers for this i:
    mov     %r10, %rax
    imul    %rdx, %rax
    lea     (%r8,%rax,8), %r11          # r11 = &A[i][0]
    mov     %r10, %rax
    imul    %rsi, %rax
    lea     (%rcx,%rax,8), %r12         # r12 = &C[i][0]

    xor     %r13, %r13                  # j = 0

    # ---------- vector loop: 4 columns of C at a time ----------
.Lj_vec:
    lea     4(%r13), %rax
    cmp     %rsi, %rax
    jg      .Lj_scalar                  # fewer than 4 columns remain

    vxorpd  %ymm0, %ymm0, %ymm0         # accumulator = 0
    lea     (%r9,%r13,8), %r15          # r15 = &B[0][j]
    xor     %r14, %r14                  # k = 0
.Lk_vec:
    cmp     %rdx, %r14
    jge     .Lk_vec_done
    vbroadcastsd    (%r11,%r14,8), %ymm1    # ymm1 = {A[i][k] x 4}
    vmulpd  (%r15), %ymm1, %ymm2            # B[k][j..j+3] * A[i][k]
    vaddpd  %ymm2, %ymm0, %ymm0
    add     %rbp, %r15                      # next row of B
    inc     %r14
    jmp     .Lk_vec
.Lk_vec_done:
    vmulpd  %ymm14, %ymm0, %ymm0            # alpha * acc
    vmulpd  (%r12,%r13,8), %ymm15, %ymm2    # beta * C[i][j..j+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r13,8)            # store C[i][j..j+3]
    add     $4, %r13
    jmp     .Lj_vec

    # ---------- scalar remainder over columns ----------
.Lj_scalar:
    cmp     %rsi, %r13
    jge     .Lj_done
    vxorpd  %xmm0, %xmm0, %xmm0         # accumulator = 0
    lea     (%r9,%r13,8), %r15          # r15 = &B[0][j]
    xor     %r14, %r14                  # k = 0
.Lk_scalar:
    cmp     %rdx, %r14
    jge     .Lk_scalar_done
    vmovsd  (%r11,%r14,8), %xmm1        # A[i][k]
    vmulsd  (%r15), %xmm1, %xmm2        # * B[k][j]
    vaddsd  %xmm2, %xmm0, %xmm0
    add     %rbp, %r15                  # next row of B
    inc     %r14
    jmp     .Lk_scalar
.Lk_scalar_done:
    vmulsd  %xmm14, %xmm0, %xmm0        # alpha * acc
    vmovsd  (%r12,%r13,8), %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2        # beta * C[i][j]
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r13,8)        # store C[i][j]
    inc     %r13
    jmp     .Lj_scalar
.Lj_done:

    inc     %r10
    jmp     .Li_loop
.Li_done:

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
