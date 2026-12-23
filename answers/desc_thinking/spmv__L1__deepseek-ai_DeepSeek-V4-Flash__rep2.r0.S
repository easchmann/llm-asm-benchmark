    .text
    .globl spmv

# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x, stack: y

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8, %r15           # val
    movq    16(%rbp), %r10      # y (since we pushed 5 regs + rbp = 48 + return addr = 56 -> after call, y is at 16(%rbp))
    movq    %r9, %r11           # x

    xorq    %rbx, %rbx          # row index i = 0

.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    movq    (%r13,%rbx,8), %rax     # rowptr[i]
    movq    8(%r13,%rbx,8), %rcx    # rowptr[i+1]

    xorpd   %xmm0, %xmm0            # sum = 0.0

.Lcol_loop:
    cmpq    %rcx, %rax
    jge     .Lstore_row

    movq    (%r14,%rax,8), %rdx     # col[k]
    movsd   (%r15,%rax,8), %xmm1    # val[k]
    mulsd   (%r11,%rdx,8), %xmm1    # val[k] * x[col[k]]
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Lcol_loop

.Lstore_row:
    movsd   %xmm0, (%r10,%rbx,8)    # y[i] = sum
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
