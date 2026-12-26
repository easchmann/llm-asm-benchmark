# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 calling convention:
#   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#   r8  = val     r9  = x       y  = on stack at 8(%rsp) on entry
#
# CSR sparse matrix - dense vector product.
# Inner loop: vectorized (AVX2, 4 doubles per iteration with vpgatherqq
# for the x-gather) while at least 4 elements remain in the row,
# scalar (SSE2/AVX) cleanup for the rest.

    .text
    .globl spmv

spmv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     40(%rsp), %r13          # y (8(%rsp) at entry, +32 for 4 pushes)

    vpcmpeqd %ymm5, %ymm5, %ymm5   # ymm5 = all-ones gather mask

.Lrow_loop:
    mov     (%rdx), %rbx            # k      = rowptr[i]
    mov     8(%rdx), %r12           # k_end  = rowptr[i+1]
    add     $8, %rdx                # advance rowptr
    lea     -4(%r12), %r14          # vector limit: last k with k+4 <= k_end
    vxorps  %xmm0, %xmm0, %xmm0    # accumulator = 0.0

.Lvec_loop:
    cmp     %r14, %rbx              # signed compare: k <= k_end-4 ?
    jg      .Lscalar_loop

    vmovdqu (%rcx,%rbx,8), %ymm1    # ymm1 = col[k..k+3]   (4 long indices)
    vmovupd (%r8,%rbx,8), %ymm2     # ymm2 = val[k..k+3]   (4 doubles)
    vpgatherqq %ymm5, (%r9,%ymm1,8), %ymm3   # ymm3 = x[col[k..k+3]]
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rbx
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %r12, %rbx              # k < k_end ?
    jge     .Lstore

    mov     (%rcx,%rbx,8), %r11     # j = col[k]
    vmovsd  (%r9,%r11,8), %xmm1     # x[j]
    vmulsd  (%r8,%rbx,8), %xmm1, %xmm1   # * val[k]
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rbx
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  %xmm0, (%r13)           # y[i] = sum
    add     $8, %r13
    dec     %rdi
    jnz     .Lrow_loop

    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
