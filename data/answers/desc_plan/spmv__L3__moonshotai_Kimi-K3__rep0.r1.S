# spmv.S -- y = A*x with A in compressed sparse row (CSR) format.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument mapping:
#   rdi = nrows, rsi = ncols (dead, reused as inner-loop end),
#   rdx = rowptr, rcx = col, r8 = val, r9 = x,
#   y   = stack argument #7, at 8(%rsp) on entry (fetched before any push).
#
# Note: x[col[j..j+3]] is built from scalar vmovsd/vmovhpd loads instead of
# vgatherqpd.  Some GNU assemblers reject the ymm-index gather form with
# "operand size mismatch", and scalar loads are no slower in practice.

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    mov     8(%rsp), %rax               # rax = y (stack arg, read BEFORE pushes)
    push    %rbx
    push    %rbp                        # the only callee-saved regs we use

    xor     %r10d, %r10d                # i = 0 (outer row index)
    test    %rdi, %rdi
    jle     .Ldone                      # safety (contract guarantees nrows >= 1)

.Lrow:                                  # ---- process row i ----
    mov     (%rdx,%r10,8), %r11         # j   = rowptr[i]   (nonzero index)
    mov     8(%rdx,%r10,8), %rsi        # end = rowptr[i+1]
    vxorpd  %ymm0, %ymm0, %ymm0         # 4-lane accumulator = 0 for this row

    lea     -4(%rsi), %rbx              # rbx = end-4 (signed; negative if < 4 nnz)
    cmp     %rbx, %r11
    jg      .Lreduce                    # fewer than 4 nonzeros -> scalar path

.Lvec:                                  # ---- 4 nonzeros per iteration ----
    mov     (%rcx,%r11,8), %rbp
    vmovsd  (%r9,%rbp,8), %xmm1         # xmm1.lo = x[col[j]]
    mov     8(%rcx,%r11,8), %rbp
    vmovhpd (%r9,%rbp,8), %xmm1, %xmm1  # xmm1.hi = x[col[j+1]]
    mov     16(%rcx,%r11,8), %rbp
    vmovsd  (%r9,%rbp,8), %xmm3         # xmm3.lo = x[col[j+2]]
    mov     24(%rcx,%r11,8), %rbp
    vmovhpd (%r9,%rbp,8), %xmm3, %xmm3  # xmm3.hi = x[col[j+3]]
    vinsertf128 $1, %xmm3, %ymm1, %ymm1 # ymm1 = x[col[j..j+3]]
    vmulpd  (%r8,%r11,8), %ymm1, %ymm1  # * val[j..j+3] (unaligned mem OK in AVX)
    vaddpd  %ymm1, %ymm0, %ymm0         # accumulate
    add     $4, %r11
    cmp     %rbx, %r11
    jle     .Lvec                       # while j <= end-4

.Lreduce:                               # ---- fold ymm0 into scalar xmm0 ----
    vextractf128 $1, %ymm0, %xmm1       # high two lanes
    vaddpd  %xmm1, %xmm0, %xmm0         # two partial sums
    vunpckhpd %xmm0, %xmm0, %xmm1       # bring high double down
    vaddsd  %xmm1, %xmm0, %xmm0         # single sum (0.0 if vector loop skipped)

    cmp     %rsi, %r11                  # ---- scalar tail: 0..3 leftovers ----
    jge     .Lstore
.Ltail:
    mov     (%rcx,%r11,8), %rbp         # k = col[j]
    vmovsd  (%r8,%r11,8), %xmm1         # val[j]
    vmulsd  (%r9,%rbp,8), %xmm1, %xmm1  # val[j] * x[k]
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r11
    cmp     %rsi, %r11
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rax,%r10,8)        # y[i] = row sum
    inc     %r10
    cmp     %rdi, %r10
    jl      .Lrow                       # while i < nrows

.Ldone:
    vzeroupper                          # we dirtied ymm; avoid AVX/SSE penalties
    pop     %rbp
    pop     %rbx
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
