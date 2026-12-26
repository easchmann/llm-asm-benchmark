# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#            const double *val, const double *x, double *y)
#
# Arguments (System V AMD64 ABI):
#   rdi = nrows
#   rsi = ncols   (unused in computation, only informative)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [stack] y  (8-byte, next after return address)
#
# Registers inside the loop:
#   r10 = row index i (0..nrows-1)
#   r11 = rowptr[i]   (current nonzero index, iterates to rowptr[i+1])
#   r12 = rowptr[i+1]
#   rax, rbx used as scratch

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # y is the 7th argument, passed on the stack.
    # Stack layout after the 5 pushes + original return address:
    # [rsp+0]  = saved r15
    # [rsp+8]  = saved r14
    # [rsp+16] = saved r13
    # [rsp+24] = saved r12
    # [rsp+32] = saved rbx
    # [rsp+40] = return address
    # [rsp+48] = y (7th arg)
    movq    48(%rsp), %r13      # r13 = y

    # rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x
    movq    %rdi, %r14          # r14 = nrows
    testq   %r14, %r14
    jle     .Ldone

    xorq    %r10, %r10          # r10 = i = 0

    # load rowptr[0] once
    movq    (%rdx), %r11        # r11 = rowptr[i]

.Lrow_loop:
    cmpq    %r14, %r10
    jge     .Ldone

    # r12 = rowptr[i+1]
    movq    8(%rdx,%r10,8), %r12

    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator = 0.0

    movq    %r11, %rax            # rax = current nnz index

    # process 4 at a time using AVX (unaligned loads/gathers emulate via scalar for col indices)
.Lnz_loop4:
    movq    %r12, %rbx
    subq    %rax, %rbx
    cmpq    $4, %rbx
    jl      .Lnz_loop1

    # load 4 column indices
    movq    (%rcx,%rax,8), %rbx
    movsd   (%r9,%rbx,8), %xmm1
    movq    8(%rcx,%rax,8), %rbx
    movsd   (%r9,%rbx,8), %xmm2
    movq    16(%rcx,%rax,8), %rbx
    movsd   (%r9,%rbx,8), %xmm3
    movq    24(%rcx,%rax,8), %rbx
    movsd   (%r9,%rbx,8), %xmm4

    # pack into ymm/xmm pairs: combine xmm1,xmm2 -> low/high of xmm5 (2 doubles)
    unpcklpd %xmm2, %xmm1          # xmm1 = [x[col0], x[col1]]
    unpcklpd %xmm4, %xmm3          # xmm3 = [x[col2], x[col3]]

    # load vals: val[rax..rax+3]
    movupd  (%r8,%rax,8), %xmm6    # xmm6 = [val0, val1]
    movupd  16(%r8,%rax,8), %xmm7  # xmm7 = [val2, val3]

    mulpd   %xmm6, %xmm1
    mulpd   %xmm7, %xmm3
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm0

    addq    $4, %rax
    jmp     .Lnz_loop4

.Lnz_loop1:
    cmpq    %r12, %rax
    jge     .Lreduce

    movq    (%rcx,%rax,8), %rbx    # column index
    movsd   (%r9,%rbx,8), %xmm1    # x[col]
    movsd   (%r8,%rax,8), %xmm2    # val
    mulsd   %xmm2, %xmm1
    movsd   %xmm0, %xmm3           # keep low part; need scalar add to full accumulator low lane
    # Add xmm1 (scalar double in low lane) into xmm0's low lane, preserving high lane
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Lnz_loop1

.Lreduce:
    # xmm0 holds two partial sums in lanes 0 and 1 (from the loop4 path) plus
    # scalar adds applied only to lane 0 via addsd (which doesn't touch lane1).
    # Extract high lane and add to low lane to get full sum.
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1          # xmm1 = [high, high]
    addsd   %xmm1, %xmm0           # xmm0 low = low+high (full sum)

    movsd   %xmm0, (%r13,%r10,8)   # y[i] = sum

    movq    %r12, %r11             # next row starts where this one ended
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spmv, .-spmv
