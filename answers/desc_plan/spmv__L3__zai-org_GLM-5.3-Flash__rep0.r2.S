# spmv - CSR sparse matrix-vector multiply
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, const double *y)
#
# System V AMD64:
#   rdi = nrows
#   rsi = ncols   (not needed: all addressing is driven by rowptr/col)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = first stack argument (24(%rsp) after the two pushes)
#
# Uses AVX1 + SSE2 only (no FMA3 required, no AVX-512).
# No calls, so volatile argument registers are free scratch:
#   r10 = row index i, r11 = nonzero index k, rax/rsi = scratch indices.

    .text
    .globl spmv
    .type spmv, @function
spmv:
    # save callee-saved registers (only rbx and r12 are used)
    push %rbx
    push %r12
    # after two pushes: 0(%rsp)=saved r12, 8(%rsp)=saved rbx,
    # 16(%rsp)=return address, 24(%rsp)=y
    mov 24(%rsp), %r12

    xor %r10, %r10                  # i = 0

.Lrow_loop:
    # start = rowptr[i], end = rowptr[i+1]
    mov (%rdx,%r10,8), %rax
    mov 8(%rdx,%r10,8), %rbx
    mov %rax, %r11                  # k = start

    # empty row?
    cmp %r11, %rbx
    jne .Lrow_nonempty
    xorps %xmm6, %xmm6
    movsd %xmm6, (%r12,%r10,8)      # y[i] = 0.0
    jmp .Lrow_next

.Lrow_nonempty:
    vpxor %ymm0, %ymm0, %ymm0       # vector accumulator (4 doubles)
    xorps %xmm1, %xmm1              # scalar accumulator (tail)

.Lvec_loop:
    # while (end - k) >= 4
    mov %rbx, %rax
    sub %r11, %rax
    cmp $4, %rax
    jb .Ltail_loop

    # ymm2 = val[k..k+3] (lane j = val[k+j])
    vmovupd (%r8,%r11,8), %ymm2

    # lanes 0,1: movlhps keeps dst's low lane (x[col[k]]) and puts
    # src's low lane (x[col[k+1]]) in the high lane -> xmm4 = [x_k, x_{k+1}]
    mov (%rcx,%r11,8), %rax         # col[k]
    mov 8(%rcx,%r11,8), %rsi        # col[k+1]
    movsd (%r9,%rax,8), %xmm4       # x[col[k]]   (dst, stays in lane 0)
    movsd (%r9,%rsi,8), %xmm5       # x[col[k+1]] (src, goes to lane 1)
    movlhps %xmm5, %xmm4            # xmm4 = [x(col k), x(col k+1)]

    # lanes 2,3: same construction -> xmm5 = [x_{k+2}, x_{k+3}]
    mov 16(%rcx,%r11,8), %rax       # col[k+2]
    mov 24(%rcx,%r11,8), %rsi       # col[k+3]
    movsd (%r9,%rax,8), %xmm5       # x[col[k+2]] (dst, stays in lane 0)
    movsd (%r9,%rsi,8), %xmm6       # x[col[k+3]] (src, goes to lane 1)
    movlhps %xmm6, %xmm5            # xmm5 = [x(col k+2), x(col k+3)]

    # ymm3 = {xmm4, xmm5} = [x_k, x_{k+1}, x_{k+2}, x_{k+3}]
    vinsertf128 $1, %xmm5, %ymm4, %ymm3

    # accumulate: ymm0 += val * x
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    add $4, %r11
    jmp .Lvec_loop

.Ltail_loop:
    # while (k < end) - scalar processing of remaining 1..3 nonzeros
    cmp %rbx, %r11
    jae .Lrow_done
    mov (%rcx,%r11,8), %rax         # col[k]
    movsd (%r8,%r11,8), %xmm4       # val[k]
    movsd (%r9,%rax,8), %xmm5       # x[col[k]]
    mulsd %xmm5, %xmm4              # val[k] * x[col[k]]
    addsd %xmm4, %xmm1
    inc %r11
    jmp .Ltail_loop

.Lrow_done:
    # horizontal reduction of ymm0: sum of 4 lanes
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = [a2, a3]
    vaddpd %xmm2, %xmm0, %xmm0      # xmm0 = [a0+a2, a1+a3]
    vpermilpd $1, %xmm0, %xmm2      # xmm2 = [a1+a3, a0+a2]
    vaddsd %xmm2, %xmm0, %xmm0      # xmm0 low = a0+a1+a2+a3
    # add scalar tail result and store y[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%r10,8)

.Lrow_next:
    inc %r10
    cmp %rdi, %r10
    jb .Lrow_loop

    vzeroupper
    pop %r12
    pop %rbx
    ret
    .size spmv, .-spmv
