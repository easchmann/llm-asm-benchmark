# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# y[i] = sum over k in [rowptr[i], rowptr[i+1]) of val[k] * x[col[k]]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX + AVX2 (vpgatherqq) for the main kernel, scalar for remainders.

    .text
    .globl  spmv
    .type   spmv, @function

# Register usage:
#   rdi : nrows (row counter, decremented)
#   rsi : rowptr[i+1]  (end index of current row)
#   rdx : rowptr        (copied to rbx)
#   rcx : rowptr[i]     (current index k into col/val)
#   r8  : unused
#   r9  : x
#   r10 : y
#   r11 : col
#   rbx : rowptr cursor (callee-saved)
#   r15 : val           (callee-saved)
#   ymm0 : vector accumulator (4 partial sums)
#   xmm2 : scalar accumulator (tail elements)
#   ymm1 : column indices (gather indices) / temp
#   ymm3 : gather mask (all ones)
#   ymm4 : gathered x values / products
#   ymm5 : val vector
spmv:
    push    %rbx
    push    %r15

    mov     24(%rsp), %r10          # y (7th argument, on the stack)
    mov     %rdx, %rbx              # rowptr
    mov     %r8,  %r15              # val
    mov     %rcx, %r11              # col (rdx/rcx args no longer needed)

    vpcmpeqd %ymm3, %ymm3, %ymm3   # gather mask = all ones

.Lrow_loop:
    mov     (%rbx), %rcx            # start = rowptr[i]
    mov     8(%rbx), %rsi           # end   = rowptr[i+1]
    add     $8, %rbx                # advance rowptr cursor

    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2    # scalar accumulator = 0

    cmp     %rsi, %rcx              # start >= end -> empty row
    jge     .Lhadd

.Lvec:                              # main loop: 4 nonzeros per iteration
    mov     %rsi, %rax
    sub     %rcx, %rax              # remaining = end - k
    cmp     $4, %rax
    jl      .Lscal

    vmovdqu (%r11,%rcx,8), %ymm1   # ymm1 = col[k..k+3]
    vpgatherqq %ymm4, (%r9,%ymm1,8), %ymm3   # ymm4 = x[col[k..k+3]]
    vmovupd (%r15,%rcx,8), %ymm5   # ymm5 = val[k..k+3]
    vmulpd  %ymm4, %ymm5, %ymm4    # products
    vaddpd  %ymm4, %ymm0, %ymm0    # accumulate
    add     $4, %rcx
    jmp     .Lvec

.Lscal:                             # tail loop: scalar remainder
    cmp     %rsi, %rcx
    jge     .Lhadd
    mov     (%r11,%rcx,8), %rax     # j = col[k]
    vmovsd  (%r15,%rcx,8), %xmm1   # val[k]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1   # val[k] * x[j]
    vaddsd  %xmm1, %xmm2, %xmm2    # scalar accumulate
    inc     %rcx
    jmp     .Lscal

.Lhadd:                             # combine accumulators and store
    vaddsd  %xmm2, %xmm0, %xmm0    # fold scalar sum into low lane

    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [s2, s3]
    vaddpd  %xmm1, %xmm0, %xmm1    # xmm1 = [s0+s2, s1+s3]
    vhaddpd %xmm1, %xmm1, %xmm1    # xmm1 low double = total sum
    vmovsd  %xmm1, (%r10)          # y[i] = sum

    add     $8, %r10
    dec     %rdi
    jne     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %rbx
    ret

    .size   spmv, .-spmv
