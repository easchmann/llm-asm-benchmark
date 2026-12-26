##
## void spmv(long nrows, long ncols, const long *rowptr, const long *col,
##           const double *val, const double *x, double *y)
##
## CSR sparse matrix - dense vector product.
##
## For each row i: y[i] = sum_j val[j] * x[col[j]] (0.0 for empty rows).
## rowptr itself drives the row loop: each iteration reads begin = (r12)
## and end = 8(r12), then advances r12 by one slot.  The boundary is
## rowptr + 8*nrows, so the last row still reads rowptr[nrows] legally.
##
## ncols < 2^31 : vector path, 4 nonzeros per group, 64-bit column
##                indices truncated to 32-bit dwords for VSIB (indices
##                are valid column numbers, hence < ncols < 2^31).
## ncols >= 2^31: fully scalar path with 64-bit indices.
##
    .text
    .globl spmv
    .type  spmv, @function

spmv:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15                  # 48 bytes pushed -> 7th arg (y) at 56(%rsp)

    mov  %rdx, %r12            # r12 = rowptr cursor
    lea  (%rdx,%rdi,8), %r15   # r15 = rowptr + nrows (one past last begin)
    mov  %r9,  %rbx            # rbx = x
    mov  56(%rsp), %rbp        # rbp = y
    vpcmpeqd %ymm7, %ymm7, %ymm7   # gather mask: gather every element

    mov  %rsi, %rax
    shr  $31, %rax
    jne  .Lscalar_only         # ncols >= 2^31 -> keep full 64-bit indices

## ---------------- vector path (ncols < 2^31) ----------------
.Lrow_loop:
    cmp  %r15, %r12
    jae  .Ldone

    mov  (%r12), %rax          # begin = rowptr[i]
    mov  8(%r12), %r10         # end   = rowptr[i+1]
    add  $8, %r12
    sub  %rax, %r10            # r10 = end - begin (number of nonzeros)

    lea  (%rcx,%rax,8), %r13   # r13 = &col[begin]
    lea  (%r8,%rax,8),  %r14   # r14 = &val[begin]

    vxorps %ymm0, %ymm0, %ymm0 # accumulator A
    vxorps %ymm1, %ymm1, %ymm1 # accumulator B

    cmp  $8, %r10
    jb   .Lvec4

.Lvec8:
    # ---- group of 4 -> ymm0 ----
    vmovdqu (%r13), %ymm2      # 4 int64 column indices
    vextracti128 $1, %ymm2, %xmm5
    vpshufd $0x88, %xmm2, %xmm3  # low dword of each qword (low half)
    vpshufd $0x88, %xmm5, %xmm5  # low dword of each qword (high half)
    vpunpcklqdq %xmm5, %xmm3, %xmm3  # xmm3 = [i0,i1,i2,i3] as dwords
    vpgatherdq %ymm7, (%rbx,%xmm3,8), %ymm4
    vmovupd (%r14), %ymm5      # val[j..j+3]
    add  $32, %r13
    add  $32, %r14
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    # ---- group of 4 -> ymm1 ----
    vmovdqu (%r13), %ymm2
    vextracti128 $1, %ymm2, %xmm5
    vpshufd $0x88, %xmm2, %xmm3
    vpshufd $0x88, %xmm5, %xmm5
    vpunpcklqdq %xmm5, %xmm3, %xmm3
    vpgatherdq %ymm7, (%rbx,%xmm3,8), %ymm4
    vmovupd (%r14), %ymm5
    add  $32, %r13
    add  $32, %r14
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    sub  $8, %r10
    cmp  $8, %r10
    jae  .Lvec8

.Lvec4:
    cmp  $4, %r10
    jb   .Lvec_rem
    vmovdqu (%r13), %ymm2
    vextracti128 $1, %ymm2, %xmm5
    vpshufd $0x88, %xmm2, %xmm3
    vpshufd $0x88, %xmm5, %xmm5
    vpunpcklqdq %xmm5, %xmm3, %xmm3
    vpgatherdq %ymm7, (%rbx,%xmm3,8), %ymm4
    vmovupd (%r14), %ymm5
    add  $32, %r13
    add  $32, %r14
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    sub  $4, %r10
    jmp  .Lvec4

.Lvec_rem:
    test %r10, %r10
    je   .Lstore
    mov  (%r13), %rdx          # full 64-bit column index
    vmovsd (%r14), %xmm2       # val[j]
    vmulsd (%rbx,%rdx,8), %xmm2, %xmm2  # * x[col[j]]
    vaddsd %xmm2, %xmm0, %xmm0
    add  $8, %r13
    add  $8, %r14
    dec  %r10
    jmp  .Lvec_rem

.Lstore:
    vaddpd %ymm1, %ymm0, %ymm0 # combine accumulators
    vmovsd %xmm0, (%rbp)       # y[i] = sum (0.0 for empty rows)
    add  $8, %rbp
    jmp  .Lrow_loop

## ------------- scalar-only path (ncols >= 2^31) -------------
.Lscalar_only:
.Lsrow_loop:
    cmp  %r15, %r12
    jae  .Ldone

    mov  (%r12), %rax
    mov  8(%r12), %r10
    add  $8, %r12
    sub  %rax, %r10
    lea  (%rcx,%rax,8), %r13
    lea  (%r8,%rax,8),  %r14
    vxorps %xmm0, %xmm0, %xmm0

.Lsacc:
    test %r10, %r10
    je   .Lsstore
    mov  (%r13), %rdx
    vmovsd (%r14), %xmm2
    vmulsd (%rbx,%rdx,8), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add  $8, %r13
    add  $8, %r14
    dec  %r10
    jmp  .Lsacc

.Lsstore:
    vmovsd %xmm0, (%rbp)
    add  $8, %rbp
    jmp  .Lsrow_loop

.Ldone:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

.size spmv, .-spmv

.section .note.GNU-stack,"",@progbits
