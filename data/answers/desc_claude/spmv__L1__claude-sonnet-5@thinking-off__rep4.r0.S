# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# SysV AMD64 argument registers on entry:
#   rdi = nrows
#   rsi = ncols   (unused)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   y   = 7th arg, passed on the stack at [rsp+8] at entry
#
# Simple, correct scalar implementation using SSE2 scalar double ops.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    # After 6 pushes (48 bytes) + return address (8 bytes) already on stack
    # at entry, the 7th argument y (originally at 8(%rsp) at entry) is now
    # at 56(%rsp).
    movq    56(%rsp), %rbp        # rbp = y pointer

    movq    %rdi, %rbx            # rbx = nrows
    movq    %rdx, %r12            # r12 = rowptr
    movq    %rcx, %r13            # r13 = col
    movq    %r8,  %r14            # r14 = val
    movq    %r9,  %r15            # r15 = x

    xorq    %r10, %r10            # r10 = i = 0
    testq   %rbx, %rbx
    jle     .Ldone

    movq    (%r12), %r11          # r11 = rowptr[0] = start of row 0

.Lrow_loop:
    cmpq    %rbx, %r10
    jge     .Ldone

    movq    8(%r12,%r10,8), %r9   # r9 = rowptr[i+1] = end of row
    # r11 currently holds rowptr[i] = start of row

    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator = 0.0

    movq    %r11, %rcx            # rcx = k, iterator from start to end

.Lnz_loop:
    cmpq    %r9, %rcx
    jge     .Lstore_row

    movq    (%r13,%rcx,8), %rax   # rax = col[k]
    vmovsd  (%r14,%rcx,8), %xmm1  # xmm1 = val[k]
    vmovsd  (%r15,%rax,8), %xmm2  # xmm2 = x[col[k]]
    vmulsd  %xmm2, %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0   # acc += xmm1

    incq    %rcx
    jmp     .Lnz_loop

.Lstore_row:
    vmovsd  %xmm0, (%rbp,%r10,8)  # y[i] = acc

    movq    %r9, %r11             # next row's start = this row's end
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv
