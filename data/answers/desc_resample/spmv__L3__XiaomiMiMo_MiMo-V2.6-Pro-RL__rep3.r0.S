# spmv:  y = A * x   for a matrix A given in CSR format.
#
#   void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#             const double *val, const double *x, double *y);
#
# System V AMD64 ABI:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      8(%rsp @entry) = y
#
# Register allocation during the loops
#   rdx : rowptr cursor (walks over rowptr[0], rowptr[1], ...)
#   rcx : col base      r8 : val base      r9 : x base
#   r11 : y cursor      rsi: rows remaining
#   r10 : k (index into col/val)   rax : kend
#   rbp : 4-element loop counter   rbx : scratch   rdi : scratch (column index)
#   xmm0..xmm3 : four independent sum accumulators   xmm4 : scratch product
#
        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbp
        pushq   %rbx

        movq    24(%rsp), %r11          # r11 = &y[0]  (7th arg, above 2 pushes)
        movq    %rdi, %rsi              # rsi = rows remaining (ncols unused)
        testq   %rsi, %rsi
        jle     .Ldone

        .p2align 4
.Lrow:
        movq    (%rdx), %r10            # r10 = k    = rowptr[i]
        movq    8(%rdx), %rax           # rax = kend = rowptr[i+1]
        addq    $8, %rdx                # next row reads rowptr[i+1], rowptr[i+2]
        cmpq    %rax, %r10
        je      .Lempty                 # empty row -> y[i] = 0

        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        movq    %rax, %rbx
        subq    %r10, %rbx              # rbx = n = #nonzeros of this row
        cmpq    $4, %rbx
        jl      .Ltail                  # short rows: straight to the tails

        movq    %rbx, %rbp
        shrq    $2, %rbp                # rbp = n/4  (>= 1)

        .p2align 4
.Lfast:
        movq    (%rcx,%r10,8), %rdi     # j = col[k]
        vmovsd  (%r9,%rdi,8), %xmm4     # xmm4 = x[j]
        vmulsd  (%r8,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        movq    8(%rcx,%r10,8), %rdi
        vmovsd  (%r9,%rdi,8), %xmm4
        vmulsd  8(%r8,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        movq    16(%rcx,%r10,8), %rdi
        vmovsd  (%r9,%rdi,8), %xmm4
        vmulsd  16(%r8,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        movq    24(%rcx,%r10,8), %rdi
        vmovsd  (%r9,%rdi,8), %xmm4
        vmulsd  24(%r8,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $4, %r10
        decq    %rbp
        jnz     .Lfast

        .p2align 4
.Ltail:
        cmpq    %rax, %r10
        jge     .Lcombine
        movq    %rax, %rbx
        subq    %r10, %rbx              # remaining = 1, 2 or 3
        cmpq    $2, %rbx
        jl      .Ltail1

        movq    (%rcx,%r10,8), %rdi
        vmovsd  (%r9,%rdi,8), %xmm4
        vmulsd  (%r8,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        movq    8(%rcx,%r10,8), %rdi
        vmovsd  (%r9,%rdi,8), %xmm4
        vmulsd  8(%r8,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        addq    $2, %r10

.Ltail1:
        cmpq    %rax, %r10
        jge     .Lcombine
        movq    (%rcx,%r10,8), %rdi
        vmovsd  (%r9,%rdi,8), %xmm4
        vmulsd  (%r8,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

.Lcombine:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
.Lstore:
        vmovsd  %xmm0, (%r11)           # y[i] = sum
        addq    $8, %r11
        decq    %rsi
        jnz     .Lrow
        jmp     .Ldone

.Lempty:
        vxorpd  %xmm0, %xmm0, %xmm0
        jmp     .Lstore

.Ldone:
        popq    %rbx
        popq    %rbp
        ret
        .size   spmv, .-spmv

        .section        .note.GNU-stack,"",@progbits
