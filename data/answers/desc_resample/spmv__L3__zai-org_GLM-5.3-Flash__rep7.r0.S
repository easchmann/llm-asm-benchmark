# spmv.S — CSR sparse matrix-vector multiply (y = A * x)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Arguments: rdi = nrows, rsi = ncols (unused), rdx = rowptr,
#            rcx = col, r8 = val, r9 = x, stack[0..] : y (7th arg)
#
# Strategy: walk the rows in order.  rowptr/col/val are laid out
# contiguously, so the col/val pointers for row i+1 are simply the
# pointers advanced past the nonzeros of row i; no re-derivation from
# rowptr is needed.  Each row's partial sums are kept in four
# independent scalar chains (SSE/AVX scalar double ops) to hide the
# multiply/add latency, and rows are fully overwritten (zeros for
# empty rows), since y is output-only.

    .text
    .globl spmv
    .type  spmv, @function
    .p2align 4
spmv:
    push %rbx
    mov  8(%rsp), %rbx        # y = 7th argument (first stack argument)

    # Register map inside the loops:
    #   rdi - rows remaining
    #   rdx - pointer into rowptr (current row's rowptr[i])
    #   rcx - pointer into col  (start of current row's nonzeros)
    #   r8  - pointer into val  (start of current row's nonzeros)
    #   r9  - x (fixed)
    #   rbx - y output pointer (advanced by one double per row)
    #   rsi - per-row nonzero count (later: tail count)
    #   r10 - number of 4-element blocks in current row
    #   rax - scratch (column index)
    #   xmm0..xmm3 - four independent partial sums
    #   xmm4, xmm5 - scratch

.Lrow:                        # ---- process one row ----
    mov  8(%rdx), %rsi        # end   = rowptr[i+1]
    sub  (%rdx), %rsi         # count = end - start
    add  $8, %rdx             # advance rowptr pointer

    vxorpd %xmm0, %xmm0, %xmm0    # zero the four accumulator chains
    vxorpd %xmm1, %xmm1, %xmm1
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3

    mov  %rsi, %r10
    shr  $2, %r10             # number of full 4-element blocks
    and  $3, %rsi             # tail element count (0..3)

    test %r10, %r10
    jz   .Ltail

    # ---- main 4-wide unrolled loop (blockwise, 4 chains) ----
.Lvec:
    # element 0 -> chain 0
    mov  0(%rcx), %rax
    vmovsd 0(%r8), %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    # element 1 -> chain 2
    mov  8(%rcx), %rax
    vmovsd 8(%r8), %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm1, %xmm1
    # element 2 -> chain 2
    mov  16(%rcx), %rax
    vmovsd 16(%r8), %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    # element 3 -> chain 3
    mov  24(%rcx), %rax
    vmovsd 24(%r8), %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3

    add  $32, %rcx
    add  $32, %r8
    dec  %r10
    jnz  .Lvec

    # ---- scalar tail (count % 4 elements) ----
.Ltail:
    test %rsi, %rsi
    jz   .Lstore
.Ltail_loop:
    mov  (%rcx), %rax
    vmovsd (%r8), %xmm4
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    add  $8, %rcx
    add  $8, %r8
    dec  %rsi
    jnz  .Ltail_loop

    # ---- reduce the four chains and store into y[i] ----
.Lstore:
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)
    add  $8, %rbx

    dec  %rdi
    jnz  .Lrow

    pop  %rbx
    ret
    .size spmv, .-spmv
