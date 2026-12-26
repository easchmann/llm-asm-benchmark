/* call-id: 931942 */
# ---------------------------------------------------------------------------
# spmv.S -- y = A * x for a CSR matrix (AVX2, VGATHERQPD).
#
#   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#             const double *val, const double *x, double *y);
#
#   for each row i:
#       y[i] = sum_{k = rowptr[i] .. rowptr[i+1]-1}  val[k] * x[col[k]]
#
# System V AMD64 (Linux):
#   rows  = %rdi   cols = %rsi (unused)   rowptr = %rdx   col = %rcx
#   val   = %r8    x    = %r9            y      = 8(%rsp)
#
# Bug fix vs. previous version: the scalar tail accumulator lived in
# %xmm3, but %ymm3 doubles as the "val" register of the second gather in
# the 8-wide loop.  Whenever a row had >= 8 nonzeros and a tail that was
# not a multiple of 4, a stale product from that loop leaked into the
# row sum (wrong results for the 200x150 test).  The scalar accumulator
# now lives in %xmm7, which no vector loop ever touches.
#
# Vector register map:
#   ymm0/ymm1 : two vector accumulators
#   ymm4      : column-index block (VSIB gather index)
#   ymm5      : all-ones gather mask (VEX.vvvv, rewritten before every
#               gather because the gather zeroes the mask bits it used)
#   ymm6      : gathered x values (destination) -- dst/mask/index are
#               three DISTINCT registers, as required by VGATHERQPD
#   ymm2/ymm3 : val blocks / products (temps only)
#   xmm7      : scalar (tail) accumulator
# Integer: rdi = rows left, r11 = &rowptr[i], rsi = &col[k], r8 = &val[k],
#          r9 = x, r10 = &y[i], rax = nonzeros left, rcx/rax temps.
# Only caller-saved registers are used; no callee-saved state to save.
# ---------------------------------------------------------------------------

        .text
        .globl  spmv
        .type   spmv,@function
        .align  16
spmv:
        movq    8(%rsp), %r10           # r10 = y (7th arg, on the stack)
        movq    %rdx, %r11              # r11 = rowptr
        movq    %rcx, %rsi              # rsi = col (ncols arg is unused)

        # elements of row 0 begin at offset rowptr[0]
        movq    (%r11), %rax
        leaq    (%rsi,%rax,8), %rsi     # &col[rowptr[0]]
        leaq    (%r8,%rax,8), %r8       # &val[rowptr[0]]
        jmp     .Lrow

.Lrow:  testq   %rdi, %rdi              # any rows left?
        jle     .Ldone
        movq    (%r11), %rcx            # start = rowptr[i]
        movq    8(%r11), %rax           # end   = rowptr[i+1]
        addq    $8, %r11                # advance rowptr cursor
        subq    %rcx, %rax              # rax = nonzeros in this row
        vpxor   %xmm0, %xmm0, %xmm0     # vector accumulator A = 0
        vpxor   %xmm1, %xmm1, %xmm1     # vector accumulator B = 0
        vpxor   %xmm7, %xmm7, %xmm7     # scalar accumulator = 0 (kept clean)

        # -------- 8 nonzeros per iteration: two 4-wide gathers ----------
.Lv8:
        cmpq    $8, %rax
        jb      .Lv4
        vpcmpeqd %ymm5, %ymm5, %ymm5    # mask = all ones (gather consumes it)
        vmovdqu (%rsi), %ymm4           # col[k .. k+3] -> gather index
        vmovupd (%r8), %ymm2            # val[k .. k+3]
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm6   # gather x[col[k .. k+3]]
        vmulpd  %ymm6, %ymm2, %ymm2     # val * x[col]
        vpcmpeqd %ymm5, %ymm5, %ymm5    # rebuild mask
        vmovdqu 32(%rsi), %ymm4         # col[k+4 .. k+7]
        vmovupd 32(%r8), %ymm3
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm6   # gather x[col[k+4 .. k+7]]
        vmulpd  %ymm6, %ymm3, %ymm3
        addq    $64, %rsi               # 8 longs
        addq    $64, %r8                # 8 doubles
        subq    $8, %rax
        vaddpd  %ymm2, %ymm0, %ymm0     # accA += products
        vaddpd  %ymm3, %ymm1, %ymm1     # accB += products
        jmp     .Lv8

        # -------- remaining multiples of 4 -------------------------------
.Lv4:
        cmpq    $4, %rax
        jb      .Ltail
        vpcmpeqd %ymm5, %ymm5, %ymm5
        vmovdqu (%rsi), %ymm4
        vmovupd (%r8), %ymm2
        vgatherqpd %ymm5, (%r9,%ymm4,8), %ymm6
        vmulpd  %ymm6, %ymm2, %ymm2
        addq    $32, %rsi
        addq    $32, %r8
        subq    $4, %rax
        vaddpd  %ymm2, %ymm0, %ymm0
        jmp     .Lv4

        # -------- scalar remainder (fewer than 4 nonzeros) ----------------
.Ltail:
        testq   %rax, %rax
        je      .Lstore
.Lsc:
        movq    (%rsi), %rcx            # column index
        vmovsd  (%r8), %xmm2            # value
        vmulsd  (%r9,%rcx,8), %xmm2, %xmm2   # val * x[col]
        vaddsd  %xmm2, %xmm7, %xmm7     # into the dedicated scalar accumulator
        addq    $8, %rsi
        addq    $8, %r8
        decq    %rax
        jne     .Lsc

        # -------- horizontal reduction, store y[i] ------------------------
.Lstore:
        vaddpd  %ymm1, %ymm0, %ymm0     # merge the two vector accumulators
        vextractf128 $1, %ymm0, %xmm1   # high two lanes
        vaddpd  %xmm1, %xmm0, %xmm0     # fold high into low -> (x0+x2, x1+x3)
        vhaddpd %xmm0, %xmm0, %xmm0     # total sum in the low lane
        vaddsd  %xmm7, %xmm0, %xmm0     # add scalar tail
        vmovsd  %xmm0, (%r10)           # y[i] = sum
        addq    $8, %r10
        decq    %rdi
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
