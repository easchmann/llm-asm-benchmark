# spmv - CSR sparse matrix times dense vector
#
# void spmv(long nrows,        %rdi
#           long ncols,        %rsi
#           const long *rowptr, %rdx
#           const long *col,    %rcx
#           const double *val,  %r8
#           const double *x,    %r9
#           double *y)          on stack: [rsp+8] at entry
#
# for each row i: y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
#
# Register use inside the body:
#   %rdi = nrows          %rsi = i (ncols is never needed by the algorithm)
#   %rdx = rowptr         %rcx = col        %r8 = val      %r9 = x
#   %rbx = y              %rax = k          %r11 = kend = rowptr[i+1]
#   %r10 = vec_end (vector loop bound), scratch in the tail loop
#   %ymm0 = vector accumulator (4 double partial sums)
#   %ymm1 = gathered x values / products    %ymm2 = col[k..k+3] indices
#   %ymm3 = gather mask (must be rebuilt each iteration; gathers clear it)
#   %xmm1 = scalar tail accumulator         %xmm2 = scratch

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %rbx          # y (7th argument, shifted by the push)

    xorl    %esi, %esi              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # (contract says nrows >= 1; be safe anyway)

    .p2align 4
.Lrow_loop:
    movq    (%rdx,%rsi,8), %rax     # k    = rowptr[i]
    movq    8(%rdx,%rsi,8), %r11    # kend = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1     # tail accumulator = 0

    movq    %r11, %r10
    subq    %rax, %r10              # len = kend - k
    andq    $-4, %r10               # round len down to a multiple of 4
    addq    %rax, %r10              # vec_end = k + (len & -4)

    cmpq    %r10, %rax
    jge     .Ltail_check            # fewer than 4 nonzeros: skip vector loop

    .p2align 4
.Lvec_loop:
    vmovdqu (%rcx,%rax,8), %ymm2            # col[k..k+3] (four 64-bit indices)
    vpcmpeqd %ymm3, %ymm3, %ymm3            # all-ones gather mask
    vgatherqpd %ymm3, (%r9,%ymm2,8), %ymm1  # ymm1 = x[col[k..k+3]] (dest != idx != mask)
    vmulpd  (%r8,%rax,8), %ymm1, %ymm1      # *= val[k..k+3] (unaligned mem ok)
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .Lvec_loop

.Ltail_check:                              # 0..3 remaining nonzeros
    cmpq    %r11, %rax
    jge     .Lreduce

    .p2align 4
.Ltail_loop:
    movq    (%rcx,%rax,8), %r10     # col[k]
    vmovsd  (%r9,%r10,8), %xmm2     # x[col[k]]
    vmulsd  (%r8,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    incq    %rax
    cmpq    %r11, %rax
    jl      .Ltail_loop

.Lreduce:                                   # horizontal sum of ymm0 + tail
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0     # fold high 128 into low 128
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     # fold lane 1 into lane 0
    vaddsd  %xmm1, %xmm0, %xmm0     # add scalar tail sum
    vmovsd  %xmm0, (%rbx,%rsi,8)    # y[i] = sum

    incq    %rsi
    cmpq    %rdi, %rsi
    jl      .Lrow_loop

.Ldone:
    vzeroupper                      # no AVX->SSE transition penalty for caller
    popq    %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
