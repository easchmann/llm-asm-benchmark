# spmv.S -- CSR sparse matrix-vector product: y = A * x
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     y    = 7th argument at 8(%rsp) on entry
#
# Strategy: per row, AVX2 processes 4 nonzeros per iteration using
# vgatherqpd for x[col[k]] (col is 64-bit, scale 8); a scalar VEX tail
# handles the remaining 0-3 nonzeros.  Walking val/col pointers carry
# over from row to row since rows are contiguous in the CSR arrays.
#
# Register usage (leaf function, caller-saved registers only, no stack use):
#   r10 = walking y pointer          r11 = row countdown
#   rdx = walking rowptr pointer     r8  = val base (constant)
#   r9  = x base (constant)          rax = walking val pointer (&val[k])
#   rcx = walking col pointer (&col[k])
#   rsi = per-row end pointer pEnd = val + 8*rowptr[i+1]
#   rdi = scratch: pEnd-32 for the vector-loop test, then scalar col index
#   ymm0 = vector accumulator (4 partial sums, zeroed per row)
#   ymm1 = col indices              ymm2 = gathered x values
#   ymm3 = gather mask (rebuilt before each gather; gather zeroes it)
#   ymm4 = val values / product     xmm5 = scalar-tail accumulator
#   xmm0/xmm1 = reduction & scalar temporaries

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    mov     8(%rsp), %r10           # r10 = y (7th argument)
    mov     %rdi, %r11              # r11 = nrows (loop countdown)

    mov     (%rdx), %rsi            # rowptr[0]
    lea     (%r8,%rsi,8), %rax      # rax = &val[rowptr[0]]  (handles rowptr[0] != 0)
    lea     (%rcx,%rsi,8), %rcx     # rcx = &col[rowptr[0]]

    # Invariant at outer-loop top:
    #   rax = &val[rowptr[i]], rcx = &col[rowptr[i]], rdx = &rowptr[i]
.Lrow:
    mov     8(%rdx), %rsi           # rowptr[i+1] (valid even for i == nrows-1)
    lea     (%r8,%rsi,8), %rsi      # rsi = pEnd = &val[rowptr[i+1]]
    lea     -32(%rsi), %rdi         # rdi = pEnd - 32 (vector-loop bound)
    vxorpd  %ymm0, %ymm0, %ymm0     # zero vector accumulator
    vxorps  %xmm5, %xmm5, %xmm5     # zero scalar-tail accumulator

    # ---- vector loop: 4 nonzeros per iteration, while rax <= pEnd-32 ----
.Lvec:
    cmp     %rdi, %rax
    ja      .Ltail                  # fewer than 4 nonzeros remain
    vmovdqu (%rcx), %ymm1           # 4 consecutive 64-bit col indices
    vpcmpeqd %ymm3, %ymm3, %ymm3    # all-ones gather mask
    vgatherqpd %ymm3, (%r9,%ymm1,8), %ymm2   # ymm2 = x[col[k..k+3]]
    vmovupd (%rax), %ymm4           # 4 consecutive val doubles
    vmulpd  %ymm2, %ymm4, %ymm4     # val * x[col]
    vaddpd  %ymm4, %ymm0, %ymm0     # accumulate 4 partial sums
    add     $32, %rax
    add     $32, %rcx
    jmp     .Lvec

    # ---- scalar tail: 0-3 leftover nonzeros (and all of short rows) ----
.Ltail:
    cmp     %rsi, %rax
    jae     .Lstore                 # row finished
    mov     (%rcx), %rdi            # col[k]
    vmovsd  (%r9,%rdi,8), %xmm1     # x[col[k]]
    vmulsd  (%rax), %xmm1, %xmm1    # val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm5, %xmm5
    add     $8, %rax
    add     $8, %rcx
    jmp     .Ltail

    # ---- reduce 4 vector partial sums + tail sum, store y[i] ----
.Lstore:
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits of accumulator
    vaddpd  %xmm1, %xmm0, %xmm0     # fold into low half: 2 partial sums
    vunpckhpd %xmm0, %xmm0, %xmm1   # lane1 in low position
    vaddsd  %xmm1, %xmm0, %xmm0     # total vector sum in low lane
    vaddsd  %xmm5, %xmm0, %xmm0     # plus scalar-tail sum
    vmovsd  %xmm0, (%r10)           # y[i] = sum  (exactly one 8-byte store)

    add     $8, %rdx                # next rowptr entry
    add     $8, %r10                # next y element
    dec     %r11
    jnz     .Lrow

    vzeroupper                      # we used ymm registers; avoid AVX-SSE stalls
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
