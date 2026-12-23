    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Entry (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Register use after prologue:
#   rdi  = i counter (counts ni down to 0)
#   rax  = nj*8 (byte length of a C/B row)
#   rbx  = (nj/4)*32 (full 4-double vector byte bound per row)
#   rcx  = cRow: pointer to C row i
#   rsi  = bRow: pointer to B row k (reset to B every i)
#   rdx  = nk (kept for aEnd computation)
#   r8   = aPtr: running pointer into A (advances 8 per k; ends each
#          i iteration exactly at the next A row)
#   r9   = B base (constant)
#   r10  = joff: byte offset within a row
#   r11  = aEnd: end of current A row (r8 + nk*8)
#   ymm15 = beta broadcast,   ymm14 = alpha broadcast
#   ymm13 = A(i,k) broadcast, ymm12 = alpha*A(i,k) broadcast
#   ymm0/ymm1 = inner-loop scratch

gemm:
    pushq   %rbx
    vbroadcastsd %xmm1, %ymm15          # beta in all 4 lanes
    vbroadcastsd %xmm0, %ymm14          # alpha in all 4 lanes
    leaq    (,%rsi,8), %rax             # rax = nj * 8
    movq    %rax, %rbx
    andq    $-32, %rbx                  # rbx = floor(nj/4) * 32

.Li_loop:
    leaq    (%r8,%rdx,8), %r11          # aEnd = aPtr + nk*8
    movq    %r9, %rsi                   # bRow = B
    xorl    %r10d, %r10d                # joff = 0

    # ---- beta pass: C(i,j) *= beta for all j ----
.Lbeta_vec:                             # 4 doubles per iteration
    cmpq    %rbx, %r10
    jae     .Lbeta_scalar
    vmovupd (%rcx,%r10), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r10)
    addq    $32, %r10
    jmp     .Lbeta_vec

.Lbeta_scalar:                          # remaining nj % 4 elements
    cmpq    %rax, %r10
    jae     .Lk_loop
    vmovsd  (%rcx,%r10), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r10)
    addq    $8, %r10
    jmp     .Lbeta_scalar

    # ---- accumulation: C(i,j) += alpha * A(i,k) * B(k,j) ----
.Lk_loop:                               # runs exactly nk times (nk >= 1)
    vbroadcastsd (%r8), %ymm13          # A(i,k) in all lanes
    vmulpd  %ymm14, %ymm13, %ymm12      # alpha * A(i,k) in all lanes
    xorl    %r10d, %r10d                # joff = 0

.Lacc_vec:                              # 4 doubles per iteration
    cmpq    %rbx, %r10
    jae     .Lacc_scalar
    vmovupd (%rcx,%r10), %ymm0          # C vector
    vmovupd (%rsi,%r10), %ymm1          # B vector
    vmulpd  %ymm12, %ymm1, %ymm1        # B * (alpha*A)
    vaddpd  %ymm1, %ymm0, %ymm0         # C + product
    vmovupd %ymm0, (%rcx,%r10)
    addq    $32, %r10
    jmp     .Lacc_vec

.Lacc_scalar:                           # remaining nj % 4 elements
    cmpq    %rax, %r10
    jae     .Lk_next
    vmovsd  (%rcx,%r10), %xmm0
    vmovsd  (%rsi,%r10), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r10)
    addq    $8, %r10
    jmp     .Lacc_scalar

.Lk_next:
    addq    $8, %r8                     # next element of A row
    addq    %rax, %rsi                  # next B row
    cmpq    %r11, %r8
    jb      .Lk_loop

    addq    %rax, %rcx                  # next C row
    decq    %rdi
    jnz     .Li_loop

    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
