# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product.  Rows are processed one at a time.
# The main loop handles 4 nonzeros per iteration using AVX2:
#   - column indices are loaded as 32-bit values (the low dwords of the
#     longs; indices are nonnegative and assumed to fit in 32 bits),
#   - x[] values are fetched with VPGATHERDQ,
#   - values and products are accumulated with YMM registers.
# A scalar loop handles the remaining 0-3 nonzeros of each row.
# No AVX-512, no function calls.

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
                        # stack: rbx,r12,r13,r14 = 32 bytes, ret addr at 32(%rsp)
    mov     %rdi, %r10          # r10 = nrows (row counter)
    mov     %rdx, %rdi          # rdi = rowptr (advanced one long per row)
    mov     %rcx, %rbx          # rbx = col base pointer
    mov     %r8,  %r12          # r12 = val base pointer
    mov     %r9,  %r13          # r13 = x base pointer
    mov     40(%rsp), %r14      # r14 = y (7th argument, on the stack)

    vpcmpeqd %ymm4, %ymm4, %ymm4    # ymm4 = gather mask: all lanes enabled

.Lrow_loop:
    mov     (%rdi), %rax        # rax = rowptr[i]     (start index)
    mov     8(%rdi), %rcx       # rcx = rowptr[i+1]   (end index)
    lea     (%rbx,%rax,8), %rdx # rdx = &col[start]
    lea     (%r12,%rax,8), %r8  # r8  = &val[start]
    sub     %rax, %rcx          # rcx = number of nonzeros in this row

    vxorps  %ymm0, %ymm0, %ymm0 # ymm0 = 4-lane accumulator (0.0)
    vxorps  %xmm5, %xmm5, %xmm5 # xmm5 = scalar tail accumulator (0.0)

.Lvec_loop:
    cmp     $4, %rcx
    jl      .Ltail
    vmovdqu (%rdx), %xmm2       # low dwords of col[k..k+3] -> index lanes
    vpgatherdq (%r13,%ymm2,8), %ymm3, %ymm4   # ymm3 = x[col[k..k+3]]
    vmovups (%r8), %ymm1        # ymm1 = val[k..k+3]
    vmulpd  %ymm1, %ymm3, %ymm3 # ymm3 = val * x
    vaddpd  %ymm3, %ymm0, %ymm0 # ymm0 += products
    add     $32, %rdx
    add     $32, %r8
    sub     $4, %rcx
    jmp     .Lvec_loop

.Ltail:
    test    %rcx, %rcx
    jz      .Lfinish_row
.Ltail_loop:
    mov     (%rdx), %rax        # rax = col[k]
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    add     $8, %rdx
    add     $8, %r8
    dec     %rcx
    jnz     .Ltail_loop

.Lfinish_row:
    # horizontal sum of ymm0: [a0,a1,a2,a3] -> a0+a1+a2+a3
    vhaddpd     %ymm0, %ymm0, %ymm0     # [a0+a1, a2+a3, a0+a1, a2+a3]
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = [a0+a1, a2+a3]
    vaddsd      %xmm1, %xmm0, %xmm0     # xmm0 low = a0+a1+a2+a3
    vaddsd      %xmm5, %xmm0, %xmm0     # add scalar-tail contribution
    vmovsd      %xmm0, (%r14)           # y[i] = result

    add     $8, %r14
    add     $8, %rdi
    dec     %r10
    jnz     .Lrow_loop

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   spmv, .-spmv
