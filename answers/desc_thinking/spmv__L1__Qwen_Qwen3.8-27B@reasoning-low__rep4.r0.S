.text
.globl spmv
.type spmv, @function
.size spmv, . - spmv

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V x86-64 calling convention:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, [rsp+8] = y

spmv:
    pushq   %rbx
    movq    16(%rsp), %r11        # y = 7th arg (stack), adjusted for push
    movq    %rdi, %r10            # save nrows
    xorq    %rax, %rax            # i = 0
    jmp     .Louter_check

.Louter_loop:
    # i = rax
    movq    (%rdx, %rax, 8), %rdi   # k = rowptr[i] (inner loop start)
    movq    8(%rdx, %rax, 8), %rsi  # end = rowptr[i+1] (inner loop bound)
    xorpd   %xmm0, %xmm0            # accumulator = 0.0

    cmpq    %rsi, %rdi
    je      .Lstore_y               # empty row: y[i] = 0

    jmp     .Linner_check

.Linner_loop:
    movsd   (%r8, %rdi, 8), %xmm1   # xmm1 = val[k]
    movq    (%rcx, %rdi, 8), %rbx   # rbx = col[k]
    movsd   (%r9, %rbx, 8), %xmm2   # xmm2 = x[col[k]]
    mulsd   %xmm2, %xmm1            # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0            # accumulate
    incq    %rdi

.Linner_check:
    cmpq    %rsi, %rdi
    jl      .Linner_loop

.Lstore_y:
    movsd   %xmm0, (%r11, %rax, 8)  # y[i] = accumulated sum
    incq    %rax

.Louter_check:
    cmpq    %r10, %rax
    jl      .Louter_loop

    popq    %rbx
    ret
