#
# jacobi2d — 2D Jacobi relaxation (5-point stencil, two sweeps per step)
#
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
# SysV args:  rdi = tsteps, rsi = n, rdx = A, rcx = B
# A and B are n x n, row-major, index i*n + j.
# Only interior points (1 <= i,j <= n-2) are written.
#
# Each interior point is evaluated as
#     0.2 * ((((a) + l) + r) + d) + u)
# in exactly the same left-to-right order as the C expression
#     0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#
# Inner loop is AVX2 vectorised over columns (4 doubles / ymm),
# the leftover 0..3 columns are done in scalar SSE/AVX.
#

        .macro  SWEEP src,dst
        # -------------------------------------------------------------
        # one sweep:  dst[i][j] = 0.2*(src[i][j] + src[i][j-1] +
        #                             src[i][j+1] + src[i+1][j] + src[i-1][j])
        # for i = 1 .. n-2, j = 1 .. n-2
        #   r15 = n, rbx = 8*n (bytes per row)
        #   rdi = vector iterations (4 columns each), rdx = scalar leftovers
        # -------------------------------------------------------------
        leaq    -2(%r15), %rax              # number of interior rows
        leaq    (\src,%rbx), %r9            # &src[1*n]   (mid row, i = 1)
        leaq    (\dst,%rbx), %r11           # &dst[1*n]   (out row, i = 1)

2:                                          # --- row loop ---
        movq    %r9, %r8
        subq    %rbx, %r8                   # &src[(i-1)*n]   (up)
        movq    %r9, %r10
        addq    %rbx, %r10                  # &src[(i+1)*n]   (down)

        xorl    %esi, %esi                  # element offset inside the row
        movq    %rdi, %rcx                  # vector trip count
        testq   %rcx, %rcx
        jz      4f

3:                                          # --- AVX2 loop, 4 columns ---
        vmovupd     8(%r9,%rsi,8), %ymm0    # cur   = src[i][j]
        vmovupd     (%r9,%rsi,8), %ymm1     # left  = src[i][j-1]
        vaddpd      %ymm1, %ymm0, %ymm0     # cur + left
        vmovupd     16(%r9,%rsi,8), %ymm1   # right = src[i][j+1]
        vaddpd      %ymm1, %ymm0, %ymm0     # + right
        vmovupd     8(%r10,%rsi,8), %ymm1   # down  = src[i+1][j]
        vaddpd      %ymm1, %ymm0, %ymm0     # + down
        vmovupd     8(%r8,%rsi,8), %ymm1    # up    = src[i-1][j]
        vaddpd      %ymm1, %ymm0, %ymm0     # + up
        vmulpd      %ymm15, %ymm0, %ymm0    # * 0.2
        vmovupd     %ymm0, 8(%r11,%rsi,8)   # dst[i][j]
        addq        $4, %rsi                # next 4 columns
        decq        %rcx
        jnz         3b

4:                                          # --- scalar tail, 0..3 columns ---
        movq    %rdx, %rcx
        testq   %rcx, %rcx
        jz      6f

5:
        vmovsd      8(%r9,%rsi,8), %xmm0    # cur
        vaddsd      (%r9,%rsi,8), %xmm0, %xmm0      # + left
        vaddsd      16(%r9,%rsi,8), %xmm0, %xmm0    # + right
        vaddsd      8(%r10,%rsi,8), %xmm0, %xmm0    # + down
        vaddsd      8(%r8,%rsi,8), %xmm0, %xmm0     # + up
        vmulsd      .LC0(%rip), %xmm0, %xmm0        # * 0.2
        vmovsd      %xmm0, 8(%r11,%rsi,8)           # dst[i][j]
        addq        $1, %rsi
        decq        %rcx
        jnz         5b

6:                                          # --- next row ---
        addq    %rbx, %r9
        addq    %rbx, %r11
        decq    %rax
        jnz     2b
        .endm

# ---------------------------------------------------------------------
        .text
        .globl  jacobi2d
        .type   jacobi2d,@function
        .balign 16
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12                  # tsteps
        movq    %rsi, %r15                  # n
        movq    %rdx, %r13                  # A
        movq    %rcx, %r14                  # B

        cmpq    $3, %r15
        jb      .Ldone                      # n < 3 : nothing to do
        testq   %r12, %r12
        jle     .Ldone                      # tsteps <= 0 : nothing to do

        leaq    0(,%r15,8), %rbx            # bytes per matrix row = 8*n
        vbroadcastsd .LC0(%rip), %ymm15     # 0.2 in all four lanes

        # trip counts for the inner loops (constant for the whole run)
        leaq    -2(%r15), %rdi              # interior columns = n-2
        movq    %rdi, %rdx
        andl    $3, %edx                    # leftover columns  (0..3)
        shrq    $2, %rdi                    # vector iterations  (4 cols each)

.Ltstep:
        SWEEP   %r13,%r14                   # B  <-  f(A)
        SWEEP   %r14,%r13                   # A  <-  f(B)
        decq    %r12
        jnz     .Ltstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

# ---------------------------------------------------------------------
        .section .rodata.cst8,"aM",@progbits,8
        .balign 8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
