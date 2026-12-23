# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# y = M*x, M in CSR format: row i has nonzeros k in [rowptr[i], rowptr[i+1]),
# value val[k] at column col[k].
#
# GNU assembler, AT&T syntax, System V AMD64 ABI (x86-64 Linux).
# Uses AVX for a 4-lane multiply-accumulate kernel; column indices and the
# x[] loads are done scalar and packed with vpunpcklqdq / vinsertf128.
# AVX-512 is not used; no calls are made.
#
# Register usage:
#   rdi : nrows (row counter, decremented)
#   rsi : rowptr[i+1]  (end index of current row)
#   rax : scratch (column indices)
#   rdx : scratch (column indices)
#   r8  : scratch (column indices)
#   r9  : x
#   r10 : y (current row)
#   r11 : col
#   rbx : rowptr cursor          (callee-saved)
#   r15 : val                    (callee-saved)
#   ymm0 : 4-lane accumulator (4 partial sums)
#   xmm2 : scalar accumulator for tail elements
#   ymm3 : x[col[k..k+3]]
#   ymm4 : val[k..k+3] / products
#   xmm1, xmm3-xmm6 : scratch

    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4

spmv:
    push    %rbx
    push    %r15

    mov     24(%rsp), %r10          # y (7th argument, first stack slot)
    mov     %rdx, %rbx              # rbx = rowptr
    mov     %r8,  %r15              # r15 = val
    mov     %rcx, %r11              # r11 = col

.Lrow_loop:                         # one row per iteration
    mov     (%rbx), %rcx            # k = rowptr[i]
    mov     8(%rbx), %rsi           # end = rowptr[i+1]
    add     $8, %rbx                # advance rowptr cursor

    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2     # scalar accumulator = 0

    cmp     %rsi, %rcx              # start >= end -> empty row
    jge     .Lcombine

.Lvec4:                             # main body: 4 nonzeros per iteration
    mov     %rsi, %rax
    sub     %rcx, %rax              # remaining = end - k
    cmp     $4, %rax
    jl      .Ltail

    mov     (%r11,%rcx,8), %rax     # c0 = col[k]
    mov     8(%r11,%rcx,8), %rdx    # c1 = col[k+1]
    mov     16(%r11,%rcx,8), %r8    # c2 = col[k+2]
    vmovsd  (%r9,%rax,8), %xmm3     # xmm3[63:0] = x[c0]
    mov     24(%r11,%rcx,8), %rax   # c3 = col[k+3]
    vmovsd  (%r9,%rdx,8), %xmm4     # xmm4[63:0] = x[c1]
    vmovsd  (%r9,%r8,8), %xmm5      # xmm5[63:0] = x[c2]
    vmovsd  (%r9,%rax,8), %xmm6     # xmm6[63:0] = x[c3]

    vpunpcklqdq %xmm4, %xmm3, %xmm3 # xmm3 = [x[c0], x[c1]]
    vpunpcklqdq %xmm6, %xmm5, %xmm5 # xmm5 = [x[c2], x[c3]]
    vinsertf128 $1, %xmm5, %ymm3, %ymm3   # ymm3 = [x[c0], x[c1], x[c2], x[c3]]

    vmovupd (%r15,%rcx,8), %ymm4    # ymm4 = val[k..k+3]
    vmulpd  %ymm3, %ymm4, %ymm4     # products, lane i = val[k+i]*x[col[k+i]]
    vaddpd  %ymm4, %ymm0, %ymm0     # accumulate
    add     $4, %rcx
    jmp     .Lvec4

.Ltail:                             # scalar remainder (0..3 elements)
    cmp     %rsi, %rcx
    jge     .Lcombine
    mov     (%r11,%rcx,8), %rax     # j = col[k]
    vmovsd  (%r15,%rcx,8), %xmm1    # xmm1 = val[k]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1    # val[k] * x[j]
    vaddsd  %xmm1, %xmm2, %xmm2     # accumulate
    inc     %rcx
    jmp     .Ltail

.Lcombine:                          # reduce accumulators, store y[i]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vaddpd  %xmm1, %xmm0, %xmm1     # xmm1 = [s0+s2, s1+s3]
    vhaddpd %xmm1, %xmm1, %xmm1     # lane 0 = s0+s1+s2+s3
    vaddsd  %xmm2, %xmm1, %xmm1     # fold in scalar tail sum (only lane 0 needed)
    vmovsd  %xmm1, (%r10)           # y[i] = sum
    add     $8, %r10
    dec     %rdi
    jne     .Lrow_loop

    vzeroupper
    pop     %r15
    pop     %rbx
    ret

    .size   spmv, .-spmv
