    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Computes C = alpha*A*B + beta*C  (all row-major).
# Strategy: for each row i, first scale C[i,:] by beta, then for each k
# perform the rank-1 update  C[i,:] += (alpha*A[i,k]) * B[k,:], vectorized
# over columns with AVX (4 doubles/ymm).

gemm:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    je      .Ldone
    test    %rsi, %rsi
    je      .Ldone

    vbroadcastsd %xmm0, %ymm4      # ymm4 = alpha in all lanes
    vbroadcastsd %xmm1, %ymm5      # ymm5 = beta  in all lanes

    xor     %r10, %r10             # i = 0
    mov     %r8,  %r12             # r12 = &A[i,0]
    mov     %rcx, %r13             # r13 = &C[i,0]

.Li_loop:
    # ---------------- C[i,:] *= beta ----------------
    mov     %rsi, %rax             # columns remaining
    mov     %r13, %rbx             # column pointer
.Lsc_vec:
    cmp     $4, %rax
    jb      .Lsc_tail
    vmovupd (%rbx), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    add     $32, %rbx
    sub     $4, %rax
    jmp     .Lsc_vec
.Lsc_tail:
    test    %rax, %rax
    je      .Lk_init
.Lsc_scalar:
    vmulsd  (%rbx), %xmm5, %xmm0
    vmovsd  %xmm0, (%rbx)
    add     $8, %rbx
    dec     %rax
    jne     .Lsc_scalar

.Lk_init:
    xor     %r11, %r11             # k = 0
    mov     %r9, %r14              # r14 = &B[k,0]

.Lk_loop:
    # ymm1 = broadcast(alpha * A[i,k])
    vmovsd  (%r12,%r11,8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1

    # ---------------- C[i,:] += a * B[k,:] ----------------
    mov     %rsi, %rax             # columns remaining
    mov     %r13, %rbx             # C pointer
    mov     %r14, %r15             # B pointer

.Lj_16:                            # 16 doubles per iteration
    cmp     $16, %rax
    jb      .Lj_4
    vmovupd (%r15),   %ymm0
    vmovupd 32(%r15), %ymm2
    vmovupd 64(%r15), %ymm3
    vmovupd 96(%r15), %ymm6
    vmulpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm6, %ymm6
    vaddpd  (%rbx),   %ymm0, %ymm0
    vaddpd  32(%rbx), %ymm2, %ymm2
    vaddpd  64(%rbx), %ymm3, %ymm3
    vaddpd  96(%rbx), %ymm6, %ymm6
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm2, 32(%rbx)
    vmovupd %ymm3, 64(%rbx)
    vmovupd %ymm6, 96(%rbx)
    add     $128, %rbx
    add     $128, %r15
    sub     $16, %rax
    jmp     .Lj_16

.Lj_4:                             # 4 doubles per iteration
    cmp     $4, %rax
    jb      .Lj_tail
    vmovupd (%r15), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%rbx), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    add     $32, %rbx
    add     $32, %r15
    sub     $4, %rax
    jmp     .Lj_4

.Lj_tail:                          # 0..3 leftover columns
    test    %rax, %rax
    je      .Lk_next
.Lj_scalar:
    vmovsd  (%r15), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rbx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)
    add     $8, %rbx
    add     $8, %r15
    dec     %rax
    jne     .Lj_scalar

.Lk_next:
    inc     %r11
    lea     (%r14,%rsi,8), %r14    # advance B by one row (nj doubles)
    cmp     %rdx, %r11
    jb      .Lk_loop

    lea     (%r12,%rdx,8), %r12    # advance A by one row (nk doubles)
    lea     (%r13,%rsi,8), %r13    # advance C by one row (nj doubles)
    inc     %r10
    cmp     %rdi, %r10
    jb      .Li_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
