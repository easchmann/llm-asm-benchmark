#
#  void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y);
#
#  CSR sparse matrix-vector product:
#
#      for (i = 0; i < nrows; i++) {
#          double s = 0.0;
#          for (p = rowptr[i]; p < rowptr[i+1]; p++)
#              s += val[p] * x[col[p]];
#          y[i] = s;
#      }
#
#  x86-64 System V ABI (Linux), GNU assembler, AT&T syntax.
#
#  Register usage:
#      rdi  nrows        rcx  col base      r10  row index i
#      rsi  ncols        r8   val base      r11  y cursor
#      rdx  rowptr       r9   x base        r12  col cursor
#                                            r13  val cursor
#                                            r14  nonzero count of row
#      rax, rbx, r15  scratch
#      xmm0..xmm3  four independent accumulators (hides add latency)
#      xmm4..xmm7  element scratch
#
#  Only 8-byte (scalar) accesses are used so nothing outside the supplied
#  arrays is ever read or written.
#

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    16(%rbp), %r11              # y (7th argument)

        xorl    %r10d, %r10d                # i = 0

.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone

        movq    (%rdx,%r10,8), %rax         # start = rowptr[i]
        movq    8(%rdx,%r10,8), %rbx        # end   = rowptr[i+1]
        incq    %r10

        leaq    (%rcx,%rax,8), %r12         # col cursor  = col + start
        leaq    (%r8,%rax,8), %r13          # val cursor  = val + start
        movq    %rbx, %r14
        subq    %rax, %r14                  # n = end - start

        vxorpd  %xmm0, %xmm0, %xmm0         # acc0 = 0
        testq   %r14, %r14
        jne     .Lrow_nonempty

        # empty row -> y[i] = 0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        jmp     .Lrow

.Lrow_nonempty:
        vxorpd  %xmm1, %xmm1, %xmm1         # acc1 = 0
        vxorpd  %xmm2, %xmm2, %xmm2         # acc2 = 0
        vxorpd  %xmm3, %xmm3, %xmm3         # acc3 = 0

        movq    %r14, %rax
        andq    $3, %rax                    # t = n & 3
        jz      .Lmulti_start
        cmpq    $2, %rax
        jb      .Lpeel1                     # t == 1
        je      .Lpeel2                     # t == 2
        # fall through: t == 3

        movq    (%r12), %rbx
        vmovsd  (%r9,%rbx,8), %xmm4
        vmulsd  (%r13), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %r12
        addq    $8, %r13

.Lpeel2:
        movq    (%r12), %rbx
        vmovsd  (%r9,%rbx,8), %xmm4
        vmulsd  (%r13), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        addq    $8, %r12
        addq    $8, %r13

.Lpeel1:
        movq    (%r12), %rbx
        vmovsd  (%r9,%rbx,8), %xmm4
        vmulsd  (%r13), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        addq    $8, %r12
        addq    $8, %r13

.Lmulti_start:
        shrq    $2, %r14                    # number of groups of four
        jz      .Lreduce

        .p2align 4
.Lgroup4:
        movq    (%r12), %rbx
        vmovsd  (%r9,%rbx,8), %xmm4
        vmulsd  (%r13), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        movq    8(%r12), %rbx
        vmovsd  (%r9,%rbx,8), %xmm5
        vmulsd  8(%r13), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1

        movq    16(%r12), %rbx
        vmovsd  (%r9,%rbx,8), %xmm6
        vmulsd  16(%r13), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2

        movq    24(%r12), %rbx
        vmovsd  (%r9,%rbx,8), %xmm7
        vmulsd  24(%r13), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm3, %xmm3

        addq    $32, %r12
        addq    $32, %r13
        decq    %r14
        jnz     .Lgroup4

.Lreduce:
        vaddsd  %xmm1, %xmm0, %xmm0         # acc0 += acc1
        vaddsd  %xmm3, %xmm2, %xmm2         # acc2 += acc3
        vaddsd  %xmm2, %xmm0, %xmm0         # acc0 += acc2
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11
        jmp     .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spmv, .-spmv
