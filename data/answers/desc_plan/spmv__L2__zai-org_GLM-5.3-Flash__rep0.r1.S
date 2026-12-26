# spmv — CSR sparse matrix–vector product, GNU assembler, AT&T syntax,
# x86-64 System V.  AVX/AVX2 only (no AVX-512, no FMA).
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V entry state:
#   rdi = nrows        rsi = ncols        rdx = rowptr
#   rcx = col          r8  = val          r9  = x
#   y   = first stack argument  ->  8(%rsp) at entry

    .text
    .globl spmv
    .p2align 4
spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15                  # 5 pushes = 40 bytes

    movq  48(%rsp), %r14        # y  (8(%rsp) entry stack arg + 40 pushes)
    movq  %rdi, %r12            # outer loop counter = nrows (>= 1 guaranteed)
    movq  %rdx, %r13            # moving pointer into rowptr
    movq  (%r13), %rbx          # rowptr[0] = first row's row_start
    leaq  (%rcx,%rbx,8), %rcx   # col  + 8*row_start   (kept as moving pointer;
    leaq  (%r8,%rbx,8), %r8     # val  + 8*row_start    advances by 8*nnz/row)
    vpcmpeqd %ymm3, %ymm3, %ymm3    # all-ones gather mask (every lane active)

# ---- Outer loop: one iteration per row --------------------------------
.Lrow:
    movq  8(%r13), %rsi         # row_end = rowptr[i+1]   (FIX: was (%r13))
    movq  %rsi, %r15
    subq  %rbx, %r15            # remaining = row_end - row_start  (= nnz)

    vxorpd %ymm0, %ymm0, %ymm0  # vector accumulator = 0
    vxorpd %xmm0, %xmm0, %xmm0  # scalar tail accumulator = 0

    .p2align 4
# Vector loop: 4 doubles per iteration, gather via full 64-bit indices.
.Lvec:
    cmpq  $4, %r15
    jb    .Ltail
    vmovups (%rcx), %ymm4       # 4 long column indices (unaligned)
    vmovupd (%r8), %ymm2        # 4 values (unaligned)
    vgatherqpd %ymm3, (%r9,%ymm4,8), %ymm1   # ymm1 = x[col[k]], vsib8,
                                            # mask ymm3, dest ymm1
    vmulpd  %ymm1, %ymm2, %ymm2 # val * x[col]
    vaddpd  %ymm2, %ymm0, %ymm0 # accumulate
    addq  $32, %rcx
    addq  $32, %r8
    subq  $4, %r15
    jmp   .Lvec

# Scalar tail: (nnz mod 4) iterations, at most 3.
.Ltail:
    testq %r15, %r15
    jz    .Lstore
    movq  (%rcx), %rax          # col[k] (full 64-bit index honored)
    vmovsd (%r8), %xmm2         # val[k]
    vmovsd (%r9,%rax,8), %xmm1  # x[col[k]]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq  $8, %rcx
    addq  $8, %r8
    subq  $1, %r15
    jmp   .Ltail

# Horizontal reduction + unconditional store (covers empty rows too: 0.0).
.Lstore:
    vextractf128 $1, %ymm0, %xmm1   # {a2, a3}
    vextractf128 $0, %ymm0, %xmm2   # {a0, a1}
    vaddpd  %xmm2, %xmm1, %xmm1     # {a0+a2, a1+a3}
    vaddsd  %xmm0, %xmm1, %xmm1     # lane0 = a0+a2+tailsum
    vunpckhpd %xmm1, %xmm1, %xmm2   # xmm2 = broadcast of lane1 (a1+a3)
    vaddsd  %xmm2, %xmm1, %xmm1     # full row sum (incl. scalar tail)
    vmovsd  %xmm1, (%r14)           # y[i] = sum

    movq  %rsi, %rbx            # row_end becomes the next row's row_start
    addq  $8, %r14              # advance y pointer
    addq  $8, %r13              # advance rowptr pointer
    subq  $1, %r12
    jnz   .Lrow

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
