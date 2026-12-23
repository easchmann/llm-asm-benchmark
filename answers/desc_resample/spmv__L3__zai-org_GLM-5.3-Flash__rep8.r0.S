# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix - dense vector product, y = A * x.
# Per row, the dot product of the row's nonzeros with x is accumulated
# in AVX2 registers: 4 elements at a time using gather instructions
# (VSIB with 64-bit indices, scale 8), with a scalar fixup for the
# trailing 1-3 elements.  Each row's accumulator is horizontally
# reduced to a single double and stored to y[i]; empty rows
# naturally produce +0.0.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
# Uses AVX/AVX2 only (no AVX-512, no FMA3).

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
        #           r8=val, r9=x, 7th arg (y) at 8(%rsp) on entry,
        #           now at 56(%rsp) after 6 pushes.
        movq    %rdx, %rsi              # rsi  = rowptr cursor
        movq    %r8,  %rbx              # rbx  = val base
        movq    %r9,  %r14              # r14  = x base
        movq    56(%rsp), %r15          # r15  = y base
                                        # rcx  = col base (kept as-is)

        # Build an all-ones opmask in ymm3 for the gathers:
        # 0.0 EQ 0.0 is true in every lane (no NaN involved).
        vpxor   %xmm3, %xmm3, %xmm3
        vcmppd  $0, %ymm3, %ymm3, %ymm3 # ymm3 = all ones
        vxorpd  %xmm0, %xmm0, %xmm0     # ymm0 = row accumulator = 0

.Lrow_loop:
        testq   %rdi, %rdi
        jz      .Ldone
        movq    (%rsi), %rax            # rb = rowptr[i]
        movq    8(%rsi), %rdx           # re = rowptr[i+1]
        addq    $8, %rsi
        leaq    (%rcx,%rax,8), %r12     # r12 = &col[rb]     (cursor)
        leaq    (%rcx,%rdx,8), %r13     # r13 = &col[re]     (row end)
        leaq    -32(%r13), %rbp         # rbp = last start where a
                                        #        full 4-block fits

.Lvector_loop:
        cmpq    %rbp, %r12
        ja      .Lscalar_rem            # fewer than 4 elements left
        vmovupd (%r12), %ymm1           # 4 column indices
        addq    $32, %r12
        vgatherqpd %ymm3, (%rbx,%ymm1,8), %ymm2   # ymm2 = val[idx]
        vgatherqpd %ymm3, (%r14,%ymm1,8), %ymm4   # ymm4 = x[idx]
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        jmp     .Lvector_loop

.Lscalar_rem:
        cmpq    %r13, %r12
        jae     .Lstore_row
        movq    (%r12), %rax            # column index
        addq    $8, %r12
        vmovsd  (%rbx,%rax,8), %xmm1    # val[idx]
        vmulsd  (%r14,%rax,8), %xmm1, %xmm1   # * x[idx]
        vaddsd  %xmm1, %xmm0, %xmm0
        jmp     .Lscalar_rem

.Lstore_row:
        # Horizontal sum of ymm0 -> one double in xmm0.
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm0, %xmm1, %xmm1     # (a0+a2, a1+a3)
        vunpckhpd %xmm1, %xmm1, %xmm2   # broadcast high lane
        vaddsd  %xmm2, %xmm1, %xmm0     # total (0.0 for empty rows)
        vmovsd  %xmm0, (%r15)
        addq    $8, %r15
        vxorpd  %xmm0, %xmm0, %xmm0     # reset accumulator for next row
        decq    %rdi
        jmp     .Lrow_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spmv, .-spmv
