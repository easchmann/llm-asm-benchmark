# =============================================================================
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
#   y = alpha * A*x + beta * B*x
#
#   A, B : n x n, row-major, element (i,j) at index i*n + j
#   tmp  : length-n scratch (permission only; untouched here)
#   x, y : length-n vectors; y is write-only
#   n >= 1, arrays do not overlap
#
# System V AMD64 argument mapping:
#   rdi = n    rsi = A    rdx = B    rcx = tmp    r8 = x    r9 = y
#   xmm0 = alpha    xmm1 = beta
#
# GNU assembler, AT&T syntax, x86-64 Linux.
# ISA: SSE2 / AVX / AVX2 only (no AVX-512, no FMA). No function calls.
#
# NOTE on the horizontal reduction: vhaddpd only adds *adjacent pairs
# within each 128-bit half* of the register.  For ymm lanes [a0,a1,a2,a3]:
#   vhaddpd x,x,x  ->  [a0+a1, a0+a1, a2+a3, a2+a3]   (lanes 2,3 never mix in)
# The two halves must therefore be combined with a full vaddpd first
# (or vextractf128 + vaddpd) before vhaddpd finishes the reduction.
# =============================================================================
        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function

# Scratch registers:
#   rcx         rows remaining
#   rsi, rdx    running pointers to current row of A / B; each advances by
#               exactly 8*n bytes per row, so they always start a row again
#   rax         running pointer into x within one row (reset per row)
#   r10 = n & 3      scalar-tail length
#   r11 = n & ~3     4-wide vector-body length
#   rdi              per-loop counters (incoming rdi = n is dead by then)
#   ymm0        accA: 4 independent partial sums of A[i][j]*x[j]
#   ymm1        accB: 4 independent partial sums of B[i][j]*x[j]
#   ymm2/3/4    x / A-row / B-row chunks, reused as reduction scratch
#   xmm13       alpha (saved because ymm0 low half is an accumulator)
#   xmm14       beta  (saved because ymm1 low half is an accumulator)
#   xmm5, xmm6  scalar-tail sums for A / B rows
#   xmm7        x[j] in scalar tail
#   xmm15       scratch
gesummv:
        mov     %rdi, %r11
        and     $-4, %r11               # r11 = n & ~3
        mov     %rdi, %r10
        and     $3, %r10                # r10 = n & 3
        mov     %rdi, %rcx              # rcx = number of rows

        vmovapd %xmm0, %xmm13           # save alpha
        vmovapd %xmm1, %xmm14           # save beta

        test    %rcx, %rcx              # defensive (spec guarantees n >= 1)
        jz      .Ldone

.Lrow_loop:
        vxorpd  %ymm0, %ymm0, %ymm0     # accA = 0
        vxorpd  %ymm1, %ymm1, %ymm1     # accB = 0
        mov     %r8, %rax               # rax = &x[0] for this row

        # ---------- 4-wide vector body: j = 0 .. (n & ~3) - 1 -------------
        mov     %r11, %rdi
        shr     $2, %rdi                # number of 4-double chunks
        test    %rdi, %rdi
        jz      .Ltail
.Lvec_loop:
        vmovupd (%rax), %ymm2           # x[j..j+3]
        vmovupd (%rsi), %ymm3           # A[i][j..j+3]
        vmovupd (%rdx), %ymm4           # B[i][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3     # A-row chunk * x chunk
        vmulpd  %ymm2, %ymm4, %ymm4     # B-row chunk * x chunk
        vaddpd  %ymm3, %ymm0, %ymm0     # accA += A*x
        vaddpd  %ymm4, %ymm1, %ymm1     # accB += B*x
        add     $32, %rax
        add     $32, %rsi
        add     $32, %rdx
        dec     %rdi
        jnz     .Lvec_loop

.Ltail:
        # ---------- scalar tail: j = (n & ~3) .. n-1 ----------------------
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
        add     $8, %rdx                # after last iteration rsi/rdx = row end
        dec     %rdi
        jnz     .Lscal_loop

.Lreduce:
        # ---------- horizontal sum of the 4 lanes -> one scalar ------------
        # First fold the upper 128-bit half into the lower one (full add,
        # crossing halves), then vhaddpd reduces the low pair; with equal
        # src/dest both resulting lanes hold the complete 4-lane sum.
        vextractf128 $1, %ymm0, %xmm15  # [a2, a3]
        vaddpd   %xmm0, %xmm15, %xmm15  # [a0+a2, a1+a3]   (crosses halves)
        vhaddpd  %xmm15, %xmm15, %xmm15 # both lanes = a0+a1+a2+a3
        vaddsd   %xmm5, %xmm15, %xmm15  # += scalar-tail sum   -> sumA
        vextractf128 $1, %ymm1, %xmm2   # [b2, b3]
        vaddpd   %xmm1, %xmm2, %xmm2    # [b0+b2, b1+b3]
        vhaddpd  %xmm2, %xmm2, %xmm2    # both lanes = b0+b1+b2+b3
        vaddsd   %xmm6, %xmm2, %xmm2    # -> sumB

        # ---------- y[i] = alpha*sumA + beta*sumB --------------------------
        vmulsd  %xmm15, %xmm13, %xmm3   # alpha * sumA
        vmulsd  %xmm2, %xmm14, %xmm4    # beta  * sumB
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)            # store y[i]
        add     $8, %r9

        dec     %rcx
        jnz     .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
