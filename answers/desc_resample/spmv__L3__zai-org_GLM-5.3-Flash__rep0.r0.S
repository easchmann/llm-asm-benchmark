# spmv -- CSR sparse matrix - dense vector multiply
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Uses AVX (256-bit) for the inner loop, scalar SSE/AVX for remainders.

    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # stack now: 0:r15 8:r14 16:r13 24:r12 32:rbx 40:retaddr 48:y

    # Keep the array bases in callee-saved registers.
    movq    %rdi, %r15              # rows remaining to process
    movq    %rdx, %rdi              # walking pointer into rowptr
    movq    %rcx, %rbx              # col base
    movq    %r8,  %r12              # val base
    movq    %r9,  %r13              # x base
    movq    48(%rsp), %r14          # y output pointer (walks with the rows)

.Lrow_loop:
    # Fetch rowptr[i] and rowptr[i+1], then advance to the next row entry.
    movq    (%rdi),   %rsi          # start index of row i
    movq    8(%rdi),  %rdx          # end index of row i
    addq    $8,       %rdi
    subq    %rsi,     %rdx          # rdx = number of nonzeros in this row

    # Per-row pointers into col[] and val[].
    leaq    (%rbx,%rsi,8), %rcx     # col_p = col + start
    leaq    (%r12,%rsi,8), %r8      # val_p = val + start

    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 4-lane accumulator (0.0)

    # Vector part: process floor(count/4) groups of 4 nonzeros.
    movq    %rdx, %r9
    andq    $-4,  %r9               # n4 = count & ~3
    leaq    (%r8,%r9,8),  %rsi      # vector-part end pointer (val side)
    cmpq    %rsi, %r8
    jae     .Lscalar

.Lvec_loop:
    vmovupd (%r8), %ymm2            # values   v0..v3

    movq    (%rcx), %rax
    vmovsd  (%r13,%rax,8), %xmm4    # x[col[j+0]]
    movq    8(%rcx), %rax
    vmovsd  (%r13,%rax,8), %xmm5    # x[col[j+1]]
    vmovlhps %xmm5, %xmm4, %xmm4    # lanes 0,1 = x[c0], x[c1]

    movq    16(%rcx), %rax
    vmovsd  (%r13,%rax,8), %xmm5    # x[col[j+2]]
    movq    24(%rcx), %rax
    vmovsd  (%r13,%rax,8), %xmm6    # x[col[j+3]]
    vunpcklpd %xmm6, %xmm5, %xmm5   # lanes 0,1 = x[c2], x[c3]
    vinsertf128 $1, %xmm5, %ymm4, %ymm4   # 4 lanes of gathered x values

    vmulpd  %ymm2, %ymm4, %ymm4     # elementwise products
    vaddpd  %ymm4, %ymm0, %ymm0     # accumulate

    addq    $32, %r8
    addq    $32, %rcx
    cmpq    %rsi, %r8
    jb      .Lvec_loop

.Lscalar:
    # Remainder: count & 3 elements, handled one at a time.
    leaq    (%r8,%rdx,8), %r9       # row end pointer (val side)
    cmpq    %r9, %r8
    jae     .Lstore
.Lscalar_loop:
    vmovsd  (%r8), %xmm2            # val[j]
    movq    (%rcx), %rax            # col[j]
    vmulsd  (%r13,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r8
    addq    $8, %rcx
    cmpq    %r9, %r8
    jb      .Lscalar_loop

.Lstore:
    # Horizontal sum of the 4 accumulator lanes.
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = {s2, s3}
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = {s0+s2, s1+s3}
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = {s1+s3, s1+s3}
    vaddsd  %xmm1, %xmm0, %xmm0     # full row sum

    vmovsd  %xmm0, (%r14)           # y[i] = sum (empty rows store 0.0)
    addq    $8, %r14
    decq    %r15
    jne     .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.Lsize_end:
    .size   spmv, .Lsize_end-spmv
