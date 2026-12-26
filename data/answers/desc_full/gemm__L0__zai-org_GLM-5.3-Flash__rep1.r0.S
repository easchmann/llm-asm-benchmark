# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64:
#   ni  -> rdi        alpha -> xmm0
#   nj  -> rsi        beta  -> xmm1
#   nk  -> rdx        C     -> rcx
#   A   -> r8         B     -> r9
#
# Row-major: (i,j) of an M x N matrix is at index i*N + j.

    .text
    .globl gemm
    .type   gemm, @function
gemm:
    /* Save callee-saved registers */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Register allocation:
       r10 = ni          rbx = nj           r12 = nk
       r15 = C base      r14 = A base       r13 = B base
       rbp = C row ptr   r9  = A row ptr    r11 = i (loop)
       r8  = k (loop)    rsi = B row ptr
       rcx = j (loop)    rdx/rdi = scratch
       xmm0 = alpha (kept for whole function)
       ymm5 = broadcast beta
       ymm2 = broadcast alpha*A[i][k]
       ymm3 = scratch vector                                */
    mov  %rdi, %r10                 /* ni */
    mov  %rsi, %rbx                 /* nj */
    mov  %rdx, %r12                 /* nk */
    mov  %rcx, %r15                 /* C */
    mov  %r8,  %r14                 /* A */
    mov  %r9,  %r13                 /* B */

    vbroadcastsd %xmm1, %ymm5       /* ymm5 = beta (4 lanes) */

    xor  %r11, %r11                 /* i = 0 */
.Li_loop:
    /* rbp = C + i*nj  (row i of C) */
    mov  %r11, %rax
    imul %rbx, %rax
    lea  (%r15,%rax,8), %rbp
    /* r9 = A + i*nk  (row i of A) */
    mov  %r11, %rax
    imul %r12, %rax
    lea  (%r14,%rax,8), %r9

    /* ---- C[i*nj + j] *= beta for all j ---- */
    mov  %rbx, %rdx                 /* vector count: nj & ~3 */
    and  $-4,  %rdx
    xor  %rcx, %rcx
.Lbeta_vec:
    cmp  %rdx, %rcx
    jae  .Lbeta_scalar
    vmulpd (%rbp,%rcx,8), %ymm5, %ymm3
    vmovupd %ymm3, (%rbp,%rcx,8)
    add  $4, %rcx
    jmp  .Lbeta_vec
.Lbeta_scalar:
    cmp  %rbx, %rcx                 /* scalar remainder */
    jae  .Lk_init
    vmulsd (%rbp,%rcx,8), %xmm1, %xmm2
    vmovsd %xmm2, (%rbp,%rcx,8)
    inc  %rcx
    jmp  .Lbeta_scalar

    /* ---- for k in 0..nk-1 ---- */
.Lk_init:
    xor  %r8, %r8                   /* k = 0 */
.Lk_loop:
    cmp  %r12, %r8
    jae  .Lnext_i

    /* bcast = alpha * A[i*nk + k] */
    vmulsd (%r9,%r8,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    /* rsi = B + k*nj  (row k of B) */
    mov  %r8, %rax
    imul %rbx, %rax
    lea  (%r13,%rax,8), %rsi

    /* ---- C[i*nj + j] += bcast * B[k*nj + j] for all j ---- */
    mov  %rbx, %rdx                 /* vector count: nj & ~3 */
    and  $-4,  %rdx
    xor  %rcx, %rcx
.Laxpy_vec:
    cmp  %rdx, %rcx
    jae  .Laxpy_scalar
    vmulpd (%rsi,%rcx,8), %ymm2, %ymm3
    vaddpd (%rbp,%rcx,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rbp,%rcx,8)
    add  $4, %rcx
    jmp  .Laxpy_vec
.Laxpy_scalar:
    cmp  %rbx, %rcx                 /* scalar remainder */
    jae  .Lk_next
    vmulsd (%rsi,%rcx,8), %xmm2, %xmm3
    vaddsd (%rbp,%rcx,8), %xmm3, %xmm3
    vmovsd %xmm3, (%rbp,%rcx,8)
    inc  %rcx
    jmp  .Laxpy_scalar
.Lk_next:
    inc  %r8
    jmp  .Lk_loop

.L_i_done:
    inc  %r11                       /* next row i */
    cmp  %r10, %r11
    jb   .Li_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    vzeroupper
    ret
.Li_loop:
    /* (fallthrough target of the i loop) */
    nop
.L_end_of_gemm:
    .size gemm, .L_end_of_gemm - gemm
