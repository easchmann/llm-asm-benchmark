    .text
    .globl spmv
    .type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Entry:  rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#         r8 = val, r9 = x, 8(%rsp) = y
spmv:
    mov 8(%rsp), %rsi           # rsi = y (ncols no longer needed)
    test %rdi, %rdi
    jle .Ldone

.Lrow_loop:
    # rax = k = rowptr[i], r11 = rowptr[i+1] - rowptr[i] (row length)
    mov (%rdx), %rax
    mov 8(%rdx), %r11
    sub %rax, %r11

    vxorpd %ymm0, %ymm0, %ymm0  # 4 partial sums = 0

    # Vector loop: process 4 nonzeros per iteration while r11 >= 4
.Lvec_loop:
    cmp $4, %r11
    jl .Lvec_done
    vmovdqu (%rcx,%rax,8), %ymm2        # col[k..k+3]
    vmovupd (%r8,%rax,8), %ymm1         # val[k..k+3]
    vxorpd %ymm4, %ymm4, %ymm4          # gather destination
    vpcmpeqd %ymm3, %ymm3, %ymm3        # all-ones mask (gather clears it)
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm4  # ymm4 = x[col[k..k+3]]
    vmulpd %ymm1, %ymm4, %ymm4          # val * x[col]
    vaddpd %ymm4, %ymm0, %ymm0          # accumulate
    add $4, %rax
    sub $4, %r11
    jmp .Lvec_loop
.Lvec_done:

    # Horizontal reduction of ymm0 into low 64 bits of xmm0
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = high 128 bits
    vaddpd %xmm1, %xmm0, %xmm0          # pairwise add
    vpermilpd $1, %xmm0, %xmm1          # xmm1 low = xmm0 high
    vaddsd %xmm1, %xmm0, %xmm0          # scalar sum in xmm0 low

    mov %r11, %r10                      # r10 = remaining count (0..3)

    # Scalar loop for the tail
.Lscalar_loop:
    test %r10, %r10
    jle .Lscalar_done
    mov (%rcx,%rax,8), %r11             # r11 = col[k]
    vmovsd (%r9,%r11,8), %xmm1          # xmm1 = x[col[k]]
    vmulsd (%r8,%rax,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    dec %r10
    jmp .Lscalar_loop
.Lscalar_done:

    vmovsd %xmm0, (%rsi)                # y[i] = sum
    add $8, %rdx                        # advance rowptr pair
    add $8, %rsi                        # advance y
    dec %rdi
    jne .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
