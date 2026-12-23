    .text
    .globl  gemm
    .type   gemm, @function
# void gemm(long ni,    /* rdi */
#           long nj,    /* rsi */
#           long nk,    /* rdx */
#           double alpha,/* xmm0 */
#           double beta, /* xmm1 */
#           double *C,  /* rcx */
#           const double *A, /* r8 */
#           const double *B) /* r9 */
#
# Register use:
#   rbx = i, r10 = k, rax = byte offset within a row
#   r11 = nj*8 (row stride in bytes, for both B and C)
#   r12 = current C row, r13 = current B row, r14 = current A element
#   r15 = (nj & ~3)*8 = bytes covered by the 4-wide vector loop
#   xmm0 = alpha, xmm1/ymm1 = beta (scalar / broadcast)
#   xmm4/ymm4 = alpha*A[i][k] (scalar / broadcast), ymm2/xmm2 = scratch
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---- one-time setup ----
    leaq    0(,%rsi,8), %r11      # r11 = nj * 8
    movq    %rsi, %r15
    andq    $-4, %r15             # nj & ~3
    shlq    $3, %r15              # r15 = (nj & ~3) * 8
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta in all 4 lanes
    movq    %rcx, %r12            # r12 = &C[0*nj]
    movq    %r8, %r14             # r14 = &A[0] (linear scan over whole A)
    xorl    %ebx, %ebx            # i = 0

.Li_loop:
    cmpq    %rdi, %rbx            # i < ni ?
    jge     .Ldone

    # ---- scale this row of C by beta ----
    xorl    %eax, %eax
.Lscale_vec:
    cmpq    %r15, %rax
    jge     .Lscale_tail2
    vmovupd (%r12,%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rax)
    addq    $32, %rax
    jmp     .Lscale_vec
.Lscale_tail2:
    testq   $2, %rsi              # 2 leftover doubles?
    jz      .Lscale_tail1
    vmovupd (%r12,%rax), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r12,%rax)
    addq    $16, %rax
.Lscale_tail1:
    testq   $1, %rsi              # 1 leftover double?
    jz      .Lscale_done
    vmovsd  (%r12,%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rax)
.Lscale_done:

    # ---- accumulate: nk sweeps over the row ----
    movq    %r9, %r13             # r13 = &B[0*nj]
    xorl    %r10d, %r10d          # k = 0
.Lk_loop:
    cmpq    %rdx, %r10            # k < nk ?
    jge     .Lk_done

    vmulsd  (%r14), %xmm0, %xmm4  # xmm4 = alpha * A[i*nk+k] (one rounding)
    vbroadcastsd %xmm4, %ymm4     # ymm4 = that scalar in all 4 lanes

    xorl    %eax, %eax
.Lacc_vec:
    cmpq    %r15, %rax
    jge     .Lacc_tail2
    vmovupd (%r13,%rax), %ymm2    # B[k][j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm2   # t * B  (second rounding)
    vaddpd  (%r12,%rax), %ymm2, %ymm2  # + C (third rounding)
    vmovupd %ymm2, (%r12,%rax)
    addq    $32, %rax
    jmp     .Lacc_vec
.Lacc_tail2:
    testq   $2, %rsi
    jz      .Lacc_tail1
    vmovupd (%r13,%rax), %xmm2
    vmulpd  %xmm4, %xmm2, %xmm2
    vaddpd  (%r12,%rax), %xmm2, %xmm2
    vmovupd %xmm2, (%r12,%rax)
    addq    $16, %rax
.Lacc_tail1:
    testq   $1, %rsi
    jz      .Lacc_done
    vmovsd  (%r13,%rax), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  (%r12,%rax), %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rax)
.Lacc_done:
    addq    $8, %r14              # next A element (linear scan)
    addq    %r11, %r13            # next row of B
    addq    $1, %r10              # k++
    jmp     .Lk_loop
.Lk_done:

    addq    %r11, %r12            # next row of C
    addq    $1, %rbx              # i++
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
