# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = nrows
#   rsi = ncols   (unused directly)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y   (7th arg on stack, after return address)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we need
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # y pointer is at [rsp + 8*7] now (6 pushes + return addr = 7 slots of 8 bytes)
    movq    56(%rsp), %r11      # y pointer

    movq    %rdi, %r12          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8,  %r15          # val
    movq    %r9,  %rbp          # x
    movq    %r11, %rbx          # y

    xorq    %r10, %r10          # row index i = 0

    testq   %r12, %r12
    jle     .Ldone

.Lrow_loop:
    # start = rowptr[i], end = rowptr[i+1]
    movq    (%r13, %r10, 8), %rax      # start
    movq    8(%r13, %r10, 8), %rcx     # end

    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator vector
    vxorpd  %xmm1, %xmm1, %xmm1        # scalar accumulator

    movq    %rax, %r8                  # j = start
    movq    %rcx, %r9                  # end

    subq    %rax, %rcx                 # count = end - start
    jle     .Lrow_done_init            # if count <= 0, skip to scalar sum (0)

    movq    %rcx, %rdx                 # count
    andq    $3, %rdx                   # remainder count mod 4
    subq    %rdx, %rcx                 # cx = number processed in groups of 4
    # rcx = full vector iterations * 4 elements (count rounded down to mult of 4)

    testq   %rcx, %rcx
    jz      .Lscalar_tail

    xorq    %r11, %r11                 # loop counter from 0 to rcx step 4
.Lvec_loop:
    # load 4 column indices: col[j], col[j+1], col[j+2], col[j+3]
    movq    (%r14, %r8, 8), %rax
    movq    (%rbp, %rax, 8), %xmm2      # x[col0] into low of xmm2 (scalar double)
    movq    8(%r14, %r8, 8), %rax
    vmovq   (%rbp, %rax, 8), %xmm3
    movq    16(%r14, %r8, 8), %rax
    vmovq   (%rbp, %rax, 8), %xmm4
    movq    24(%r14, %r8, 8), %rax
    vmovq   (%rbp, %rax, 8), %xmm5

    vunpcklpd %xmm3, %xmm2, %xmm2        # xmm2 = [x0, x1]
    vunpcklpd %xmm5, %xmm4, %xmm4        # xmm4 = [x2, x3]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2  # ymm2 = [x0,x1,x2,x3]

    vmovupd (%r15, %r8, 8), %ymm6        # val[j..j+3]

    vfmadd231pd %ymm6, %ymm2, %ymm0       # ymm0 += ymm6 * ymm2

    addq    $4, %r8
    addq    $4, %r11
    cmpq    %rcx, %r11
    jb      .Lvec_loop

.Lscalar_tail:
    movq    %rdx, %rcx                   # remainder count
    testq   %rcx, %rcx
    jz      .Lreduce

.Lscalar_loop:
    movq    (%r14, %r8, 8), %rax         # col[j]
    vmovsd  (%r15, %r8, 8), %xmm2        # val[j]
    vmovsd  (%rbp, %rax, 8), %xmm3       # x[col[j]]
    vfmadd231sd %xmm3, %xmm2, %xmm1      # xmm1 += val*x
    incq    %r8
    decq    %rcx
    jnz     .Lscalar_loop

.Lreduce:
    # horizontal sum of ymm0 (4 doubles) + xmm1 (scalar)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0          # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0          # xmm0[0] = a0+a1+a2+a3
    vaddsd  %xmm1, %xmm0, %xmm0          # add scalar tail sum

    vmovsd  %xmm0, (%rbx, %r10, 8)       # y[i] = sum
    jmp     .Lrow_next

.Lrow_done_init:
    # empty row or no nonzeros: y[i] = 0
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %r10, 8)

.Lrow_next:
    incq    %r10
    cmpq    %r12, %r10
    jb      .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size spmv, .-spmv
