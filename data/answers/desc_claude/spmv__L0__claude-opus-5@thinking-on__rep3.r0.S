    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#   rdi = nrows
#   rsi = ncols            (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   56(%rsp) = y           (after the 6 callee-saved pushes)

spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    56(%rsp), %r10          # y
    xorq    %r11, %r11              # i = 0
    movq    (%rdx), %rax            # k = rowptr[0]

    .p2align 4
.Lrow:
    movq    8(%rdx,%r11,8), %rbx    # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0
    movq    %rbx, %rbp
    subq    $4, %rbp                # last k allowing a full block of 4
    cmpq    %rbp, %rax
    jg      .Ltail

    .p2align 4
.Lblock4:
    movq    (%rcx,%rax,8), %r12     # col[k+0]
    movq    8(%rcx,%rax,8), %r13    # col[k+1]
    movq    16(%rcx,%rax,8), %r14   # col[k+2]
    movq    24(%rcx,%rax,8), %r15   # col[k+3]

    vmovsd  (%r9,%r12,8), %xmm1     # x[col[k+0]]
    vmovsd  (%r9,%r13,8), %xmm2
    vmovsd  (%r9,%r14,8), %xmm3
    vmovsd  (%r9,%r15,8), %xmm4

    vmulsd  (%r8,%rax,8), %xmm1, %xmm1      # val[k+0]*x[...]
    vmulsd  8(%r8,%rax,8), %xmm2, %xmm2
    vmulsd  16(%r8,%rax,8), %xmm3, %xmm3
    vmulsd  24(%r8,%rax,8), %xmm4, %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0             # strict sequential accumulation
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $4, %rax
    cmpq    %rbp, %rax
    jle     .Lblock4

    .p2align 4
.Ltail:
    cmpq    %rbx, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %r12
    vmovsd  (%r9,%r12,8), %xmm1
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rbx, %rax
    jl      .Ltail

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    # y[i] = s
    movq    %rbx, %rax              # k = rowptr[i+1] for the next row
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
