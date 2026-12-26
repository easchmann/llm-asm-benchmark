#
# gemm:  C = alpha * A * B + beta * C   (row-major, double precision)
#
# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B);
#
# System V AMD64 ABI:
#   %rdi = ni   %rsi = nj   %rdx = nk
#   %xmm0 = alpha  %xmm1 = beta
#   %rcx = C   %r8 = A   %r9 = B
#
# Algorithm:
#   Phase 1:  C[i][j] *= beta                for all i, j
#   Phase 2:  for i = 0..ni-1
#               for k = 0..nk-1
#                 s = alpha * A[i][k]
#                 for j = 0..nj-1  (vectorised, width 4)
#                     C[i][j] += s * B[k][j]
#
# Register usage after the setup phase:
#   %rbx  = njb    = nj*8        row byte stride of B and C
#   %r13  = nvecb  = njb & ~31   bytes covered by the 4-double vector loop
#   %r12  = nk                    (immutable)
#   %rsi  = C base
#   %r8   = running pointer into A   (+8 per k, row advances automatically)
#   %r9   = B base (constant)
#   %r10  = running pointer into B   (+njb per k, reset to %r9 per row)
#   %rcx  = running pointer into C   (+njb per row)
#   %r11  = byte offset inside the current row (0, 32, 64, ...)
#   %ymm3 = broadcast(alpha)
#   %ymm4 = broadcast(beta)
#   %ymm2 = broadcast(alpha*A[i][k])
#

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        subq    $16, %rsp               # scratch for the two broadcasts

        # ---- setup -------------------------------------------------------
        leaq    (,%rsi,8), %rbx         # rbx = njb = nj*8
        movq    %rbx, %r13
        andq    $-32, %r13              # r13 = nvecb = (nj/4)*32
        movq    %rdx, %r12              # r12 = nk
        movq    %rcx, %rsi              # rsi = C base
        movq    %rdi, %rax              # rax = ni  (phase-1 row counter)

        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm3      # ymm3 = alpha broadcast
        vbroadcastsd 8(%rsp), %ymm4     # ymm4 = beta  broadcast

        # If beta == 1.0 exactly, the scaling of C is the identity.
        vcomisd .Lone(%rip), %xmm1
        jp      .Lscale                 # unordered (NaN): still scale
        je      .Lnoscale               # beta == 1.0: skip phase 1

        # ---- phase 1:  C *= beta ----------------------------------------
.Lscale:
        movq    %rsi, %rcx              # rcx = current C row
.Lscale_row:
        xorq    %r11, %r11
        testq   %r13, %r13
        jz      .Lscale_tail
.Lscale_vec:
        vmovupd (%rcx,%r11), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx,%r11)
        addq    $32, %r11
        cmpq    %r13, %r11
        jb      .Lscale_vec
.Lscale_tail:
        cmpq    %rbx, %r11
        jae     .Lscale_next
.Lscale_tail_loop:
        vmovsd  (%rcx,%r11), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%r11)
        addq    $8, %r11
        cmpq    %rbx, %r11
        jb      .Lscale_tail_loop
.Lscale_next:
        addq    %rbx, %rcx              # next row of C
        decq    %rax
        jnz     .Lscale_row

        # ---- phase 2:  C[i][j] += alpha*A[i][k] * B[k][j] ---------------
.Lnoscale:
        movq    %rsi, %rcx              # rcx = current C row
.Lrow:
        movq    %r12, %rdx              # k counter = nk
        movq    %r9, %r10               # B row pointer = B base
.Lk:
        vbroadcastsd (%r8), %ymm2       # broadcast A[i][k]
        vmulpd  %ymm3, %ymm2, %ymm2     # ymm2 = alpha * A[i][k] (all lanes)

        xorq    %r11, %r11
        testq   %r13, %r13
        jz      .Lk_tail
.Lk_vec:
        vmovupd (%r10,%r11), %ymm0      # B[k][j..j+3]
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd (%rcx,%r11), %ymm1      # C[i][j..j+3]
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rcx,%r11)
        addq    $32, %r11
        cmpq    %r13, %r11
        jb      .Lk_vec
.Lk_tail:
        cmpq    %rbx, %r11
        jae     .Lk_next
.Lk_tail_loop:
        vmovsd  (%r10,%r11), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%rcx,%r11), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx,%r11)
        addq    $8, %r11
        cmpq    %rbx, %r11
        jb      .Lk_tail_loop
.Lk_next:
        addq    %rbx, %r10              # next row of B
        addq    $8, %r8                 # next element of the A row
        decq    %rdx
        jnz     .Lk

        addq    %rbx, %rcx              # next row of C
        decq    %rdi
        jnz     .Lrow

        # ---- epilogue ---------------------------------------------------
        addq    $16, %rsp
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .rodata
        .p2align 3
.Lone:
        .double 1.0

        .section .note.GNU-stack,"",@progbits
