# =============================================================================
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
#     y = alpha * A*x + beta * B*x
#
#   * A, B : n x n, row-major, element (i,j) at A[i*n + j] / B[i*n + j]
#   * tmp  : scratch of length n (not needed here; left untouched)
#   * x, y : length-n vectors; y is pure output
#   * n >= 1, no arrays overlap
#
# GNU assembler, AT&T syntax, x86-64 System V (Linux).
# ISA: SSE2 / AVX / AVX2 only (no AVX-512, no FMA). No external calls.
# =============================================================================

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function

# Entry (System V AMD64):
#   rdi = n          xmm0 = alpha
#   rsi = A          xmm1 = beta
#   rdx = B          rcx  = tmp (clobbered, unused)
#   r8  = x          r9   = y
#
# Internal registers:
#   rcx              rows remaining
#   rsi, rdx         running pointers into the current row of A / B
#                    (advance by 8*n bytes per row, landing on next row start)
#   rax              running pointer into x within a row
#   r10 = n & 3      number of scalar-tail elements
#   r11 = n & ~3     number of elements handled by the 4-wide vector loop
#   rdi              scratch loop counters
#   ymm0             accA: 4 partial sums of A[i][j]*x[j]
#   ymm1             accB: 4 partial sums of B[i][j]*x[j]
#   ymm2/3/4         chunks of x / A-row / B-row (+ reduction temp)
#   ymm13            alpha broadcast to all lanes
#   ymm14            beta  broadcast to all lanes
#   ymm15, xmm5..7   scratch
gesummv:
        mov     %rdi, %r11
        and     $-4, %r11               # r11 = n & ~3  (4-wide body length)
        mov     %rdi, %r10
        and     $3, %r10                # r10 = n & 3   (scalar tail length)
        mov     %rdi, %rcx              # rcx = number of rows

        vbroadcastsd %xmm0, %ymm13      # alpha in every lane
        vbroadcastsd %xmm1, %ymm14      # beta  in every lane

.Lrow_loop:
        vxorpd  %ymm0, %ymm0, %ymm0     # accA = 0
        vxorpd  %ymm1, %ymm1, %ymm1     # accB = 0
        mov     %r8, %rax               # x pointer for this row

        # ---------- 4-wide vector body: j = 0 .. (n & ~3) - 1 ---------------
        mov     %r11, %rdi
        shr     $2, %rdi                # number of 4-double chunks
        test    %rdi, %rdi
        jz      .Ltail
.Lvec_loop:
        vmovupd (%rax), %ymm2           # x[j..j+3]
        vmovupd (%rsi), %ymm3           # A[i][j..j+3]
        vmovupd (%rdx), %ymm4           # B[i][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3     # A row chunk * x chunk
        vmulpd  %ymm2, %ymm4, %ymm4     # B row chunk * x chunk
        vaddpd  %ymm3, %ymm0, %ymm0     # accA += A*x
        vaddpd  %ymm4, %ymm1, %ymm1     # accB += B*x
        add     $32, %rax
        add     $32, %rsi
        add     $32, %rdx
        dec     %rdi
        jnz     .Lvec_loop

.Ltail:
        # ---------- scalar tail: j = (n & ~3) .. n-1 ------------------------
        vxorpd  %xmm5, %xmm5, %xmm5     # tail sumA = 0
        vxorpd  %xmm6, %xmm6, %xmm6     # tail sumB = 0
        mov     %r10, %rdi
        test    %rdi, %rdi
        jz      .Lreduce
.Lscal_loop:
        vmovsd  (%rax), %xmm7           # x[j]
        vmovsd  (%rsi), %xmm15          # A[i][j]
        vmulsd  %xmm7, %xmm15, %xmm15   # A[i][j] * x[j]
        vaddsd  %xmm15, %xmm5, %xmm5
        vmovsd  (%rdx), %xmm15          # B[i][j]
        vmulsd  %xmm7, %xmm15, %xmm15   # B[i][j] * x[j]
        vaddsd  %xmm15, %xmm6, %xmm6
        add     $8, %rax
        add     $8, %rsi
        add     $8, %rdx                # rsi/rdx now point at the next row
        dec     %rdi
        jnz     .Lscal_loop

.Lreduce:
        # ---------- horizontal reduction of the 4-lane accumulators ---------
        vhaddpd %ymm0, %ymm0, %ymm15    # [a0+a1, a2+a3, a0+a1, a2+a3]
        vhaddpd %ymm15, %ymm15, %ymm15  # all lanes = sum_j A[i][j]*x[j]
        vhaddpd %ymm1, %ymm1, %ymm2     # [b0+b1, b2+b3, b0+b1, b2+b3]
        vhaddpd %ymm2, %ymm2, %ymm2     # all lanes = sum_j B[i][j]*x[j]
        vaddsd  %xmm5, %xmm15, %xmm15   # add scalar-tail sum (0 if none)
        vaddsd  %xmm6, %xmm2, %xmm2

        # ---------- y[i] = alpha*sumA + beta*sumB ----------------------------
        vmulsd  %xmm15, %xmm13, %xmm3   # alpha * sumA
        vmulsd  %xmm2, %xmm14, %xmm4    # beta  * sumB
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)            # store y[i]
        add     $8, %r9

        dec     %rcx
        jnz     .Lrow_loop

        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
