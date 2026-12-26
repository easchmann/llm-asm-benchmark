    .text
    .globl spmv
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# System V AMD64 calling convention.
spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = nrows
    movq    %rdx, %r13          # r13 = rowptr
    movq    %rcx, %r14          # r14 = col
    movq    %r8,  %r15          # r15 = val
    movq    %r9,  %rbx          # rbx = x
    movq    56(%rsp), %r10      # r10 = y (7th argument on stack)

    xorq    %r11, %r11          # i = 0

.Lrow_loop:
    cmpq    %r12, %r11
    jge     .Ldone

    # start = rowptr[i], end = rowptr[i+1]
    movq    (%r13, %r11, 8), %rax
    movq    8(%r13, %r11, 8), %rcx

    movq    %rax, %rsi          # k = start
    cmpq    %rcx, %rsi
    jge     .Lrow_empty

    vxorpd  %ymm0, %ymm0, %ymm0 # AVX accumulator (4 doubles)
    vxorpd  %xmm1, %xmm1, %xmm1 # scalar accumulator for tail

.Lvector_loop:
    # if (end - k) >= 4, process 4 at a time
    movq    %rcx, %rdx
    subq    %rsi, %rdx
    cmpq    $4, %rdx
    jl      .Lscalar_tail

    vmovupd (%r15, %rsi, 8), %ymm2   # load 4 val[k..k+3]
    vmovdqu (%r14, %rsi, 8), %ymm3   # load 4 col indices
    vpcmpeqd %ymm4, %ymm4, %ymm4     # mask = all ones
    vgatherdpd %ymm4, (%rbx, %ymm3, 8), %ymm5  # gather x[col[k..k+3]]
    vmulpd  %ymm2, %ymm5, %ymm5      # val * x
    vaddpd  %ymm0, %ymm5, %ymm0      # accumulate
    addq    $4, %rsi
    jmp     .Lvector_loop

.Lscalar_tail:
    cmpq    %rcx, %rsi
    jge     .Lreduce

.Lscalar_loop:
    movq    (%r14, %rsi, 8), %rax    # col[k]
    vmovsd  (%r15, %rsi, 8), %xmm2   # val[k]
    vmovsd  (%rbx, %rax, 8), %xmm3   # x[col[k]]
    vmulsd  %xmm2, %xmm3, %xmm2      # val * x
    vaddsd  %xmm1, %xmm2, %xmm1      # accumulate scalar
    incq    %rsi
    cmpq    %rcx, %rsi
    jl      .Lscalar_loop

.Lreduce:
    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm2    # high 128 bits
    vaddpd  %xmm0, %xmm2, %xmm0      # low + high pairs
    vhaddpd %xmm0, %xmm0, %xmm0      # sum the two doubles
    vaddsd  %xmm0, %xmm1, %xmm1      # add to scalar tail
    vmovsd  %xmm1, (%r10, %r11, 8)   # y[i] = total
    jmp     .Lnext_row

.Lrow_empty:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10, %r11, 8)   # y[i] = 0.0

.Lnext_row:
    incq    %r11
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
