        .text
        .globl  spmv
        .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows        rsi = ncols (unused)
#   rdx = rowptr       rcx = col
#   r8  = val          r9  = x
#   8(%rsp) = y   (7th argument, on entry)
#
# Registers used in the loop:
#   r14 = rows left           r13 = &rowptr[i]
#   rbp = col base            r12 = val base
#   rbx = x base              r15 = &y[i]
#
# The summation is performed strictly sequentially (single accumulator,
# addsd in increasing k order) so the FP result is bit-identical to the
# reference scalar C code.  The unrolling of the inner loop only serves to
# expose ILP in the loads (col, x[col], val) and hides loop overhead.

        .p2align 4
spmv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r13              # r13 = rowptr
        movq    %rcx, %rbp              # rbp = col
        movq    %r8,  %r12              # r12 = val
        movq    %r9,  %rbx              # rbx = x
        movq    56(%rsp), %r15          # r15 = y   (after 6 pushes)
        movq    %rdi, %r14              # r14 = nrows

        testq   %r14, %r14
        jle     .Lexit

        # ---------------------- per-row loop ----------------------
.Lrow:
        movq    (%r13), %rax            # kstart = rowptr[i]
        movq    8(%r13), %rdx           # kend   = rowptr[i+1]
        subq    %rax, %rdx              # len    = kend - kstart
        jle     .Lempty                 # empty row -> y[i] = 0.0

        leaq    (%rbp,%rax,8), %rdi     # &col[kstart]
        leaq    (%r12,%rax,8), %rsi     # &val[kstart]

        xorpd   %xmm0, %xmm0            # s = 0.0

        # Process (len & 3) elements first, then len/4 groups of four.
        # This preserves the sequential summation order exactly.
        movq    %rdx, %rcx
        andq    $3, %rcx
        je      .Lgroups

        # ---------------- scalar remainder (1..3 elems) ----------------
.Ltail:
        movq    (%rdi), %rax
        movsd   (%rbx,%rax,8), %xmm1    # x[col[k]]
        mulsd   (%rsi), %xmm1           # * val[k]
        addsd   %xmm1, %xmm0            # s += ...
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jne     .Ltail

        # --------------------- groups of 4 elements --------------------
.Lgroups:
        shrq    $2, %rdx                # number of 4-element groups
        je      .Lstore

        .p2align 4
.Lgroup:
        # 4 column indices (clears the loop-carried load usage)
        movq    (%rdi), %rax
        movq    8(%rdi), %r8
        movq    16(%rdi), %r9
        movq    24(%rdi), %r10

        # 4 scatter-free indirect loads of x (all independent)
        movsd   (%rbx,%rax,8), %xmm1
        movsd   (%rbx,%r8,8), %xmm2
        movsd   (%rbx,%r9,8), %xmm3
        movsd   (%rbx,%r10,8), %xmm4

        # 4 multiplications with val[k..k+3]
        mulsd   (%rsi), %xmm1
        mulsd   8(%rsi), %xmm2
        mulsd   16(%rsi), %xmm3
        mulsd   24(%rsi), %xmm4

        # sequential accumulation, in increasing k order (exact semantics)
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0
        addsd   %xmm4, %xmm0

        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rdx
        jne     .Lgroup

        # ----------------------- store y[i] ---------------------------
.Lstore:
        movsd   %xmm0, (%r15)

.Lnext:
        addq    $8, %r15
        addq    $8, %r13
        decq    %r14
        jne     .Lrow
        jmp     .Lexit

        # ------------------------- empty row ---------------------------
.Lempty:
        xorpd   %xmm0, %xmm0            # +0.0
        movsd   %xmm0, (%r15)
        jmp     .Lnext

.Lexit:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
