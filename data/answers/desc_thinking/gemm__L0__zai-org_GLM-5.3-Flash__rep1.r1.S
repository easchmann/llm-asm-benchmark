# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# System V AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Register usage inside:
#   r13 = pointer to start of current C row
#   r11 = pointer to current element of A row (advances 8 bytes per k)
#   r10 = working pointer into C row
#   r12 = k counter (counts down from nk; k = nk - r12)
#   rbx = j counter
#   r14 = working pointer into B row
#   xmm6 = beta (scalar copy), xmm7 = alpha (scalar copy)
#   ymm1 = beta broadcast
#   ymm0 = alpha * A[i][k] broadcast
#   ymm2..ymm4 = temporaries

    .text
    .globl gemm
    .type  gemm, @function
    .p2align 4
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq   %rcx, %r13             # r13 = C row start
    movq   %r8,  %r11             # r11 = A row start
    movapd %xmm1, %xmm6           # xmm6 = beta (keep scalar copy)
    movapd %xmm0, %xmm7           # xmm7 = alpha (keep scalar copy)

.Lrow_loop:                       # for i in 0..ni
    movq   %r13, %r10

    # ---- C[i][*] *= beta ----
    vbroadcastsd %xmm6, %ymm1
    movq   %rsi, %rbx             # j = nj
.Lbeta_vec:
    cmpq   $4, %rbx
    jb     .Lbeta_tail
    vmovupd (%r10), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    addq   $32, %r10
    subq   $4, %rbx
    jmp    .Lbeta_vec
.Lbeta_tail:
    testq  %rbx, %rbx
    jz     .Lk_init
.Lbeta_scalar:                    # handle up to 3 remaining elements
    vmovsd (%r10), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    addq   $8, %r10
    decq   %rbx
    jnz    .Lbeta_scalar

.Lk_init:
    movq   %rdx, %r12             # r12 = nk (counts down; k = nk - r12)
.Lk_body:                         # for k in 0..nk-1
    movq   %r13, %r10             # r10 = C row start

    # ---- aikb = alpha * A[i][k] ----
    vmulsd (%r11), %xmm7, %xmm5
    vbroadcastsd %xmm5, %ymm0

    # ---- B row pointer: B + k * nj, where k = nk - r12 ----
    movq   %rdx, %rax
    subq   %r12, %rax             # rax = k
    imulq  %rsi, %rax
    leaq   (%r9,%rax,8), %r14

    movq   %rsi, %rbx             # j = nj
.Lfma_vec:
    cmpq   $4, %rbx
    jb     .Lfma_tail
    vmovupd (%r10), %ymm2
    vmovupd (%r14), %ymm3
    vmulpd %ymm0, %ymm3, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    addq   $32, %r10
    addq   $32, %r14
    subq   $4, %rbx
    jmp    .Lfma_vec
.Lfma_tail:
    testq  %rbx, %rbx
    jz     .Lk_next
.Lfma_scalar:                     # handle up to 3 remaining elements
    vmovsd (%r10), %xmm2
    vmovsd (%r14), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)
    addq   $8, %r10
    addq   $8, %r14
    decq   %rbx
    jnz    .Lfma_scalar
.Lk_next:
    addq   $8, %r11               # next A element (A[i][k+1])
    decq   %r12
    jnz    .Lk_body

    # ---- advance to next row ----
    leaq   (%r13,%rsi,8), %r13    # C row start += nj
    decq   %rdi
    jnz    .Lrow_loop

    vzeroupper
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret
    .size gemm, .-gemm
