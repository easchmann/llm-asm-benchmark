    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
#   rdi = nrows
#   rsi = ncols          (unused, recycled to hold y)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y          (7th argument, loaded before pushing anything)
#
# Register roles inside:
#   rax = i (row index)
#   r10 = k (running nonzero position)
#   r11 = end = rowptr[i+1]
#   rsi = y
#   rbx = scratch (end-4 in vector loop, col[k] in scalar loop)
#   ymm0 = vector accumulator
#   xmm1 = scalar remainder accumulator
#   ymm2 = 4 col indices,   ymm3 = 4 vals,  ymm4 = gathered x, ymm5 = gather mask

spmv:
    mov     8(%rsp), %rsi           # y pointer (now rsi = y, ncols no longer needed)
    push    %rbx                    # sole callee-saved register used
    xor     %eax, %eax              # i = 0

.Louter:
    cmp     %rdi, %rax              # while (i < nrows), signed
    jge     .Lexit
    mov     (%rdx,%rax,8), %r10     # r10 = start = rowptr[i]
    mov     8(%rdx,%rax,8), %r11    # r11 = end   = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator = 0
    lea     -4(%r11), %rbx          # rbx = end - 4 (vector loop guard)

    # ---- vector loop: process 4 nonzeros per iteration ----
.Lvloop:
    cmp     %rbx, %r10              # while (k <= end - 4)
    jg      .Lsloop
    vmovdqu (%rcx,%r10,8), %ymm2    # 4 column indices
    vmovupd (%r8,%r10,8), %ymm3     # 4 values
    vpcmpeqd %ymm5, %ymm5, %ymm5    # gather mask = all ones
    vgatherqpd %ymm5, (%r9,%ymm2,8), %ymm4   # ymm4 = x[col[k..k+3]]
    vmulpd  %ymm4, %ymm3, %ymm3     # val * x[col]
    vaddpd  %ymm3, %ymm0, %ymm0     # accumulate
    add     $4, %r10
    jmp     .Lvloop

    # ---- scalar remainder: 0..3 leftover elements ----
.Lsloop:
    cmp     %r11, %r10              # while (k < end)
    jge     .Lreduce
    mov     (%rcx,%r10,8), %rbx     # rbx = col[k]
    vmovsd  (%r8,%r10,8), %xmm2     # xmm2 = val[k]
    vmulsd  (%r9,%rbx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    inc     %r10
    jmp     .Lsloop

    # ---- horizontal sum of ymm0 + remainder, store y[i] ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = lanes 2,3
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = lane0+lane2, lane1+lane3
    vunpckhpd %xmm0, %xmm0, %xmm2   # xmm2 low = high double of xmm0
    vaddsd  %xmm2, %xmm0, %xmm0     # total of 4 lanes in xmm0 low
    vaddsd  %xmm1, %xmm0, %xmm0     # add scalar remainder
    vmovsd  %xmm0, (%rsi,%rax,8)    # y[i] = sum
    inc     %rax
    jmp     .Louter

.Lexit:
    vzeroupper
    pop     %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
