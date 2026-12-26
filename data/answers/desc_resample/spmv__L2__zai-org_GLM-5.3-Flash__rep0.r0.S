# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# y = A*x for CSR matrix (rowptr, col, val), rows may be empty.
# Uses AVX2: processes 2 nonzeros per iteration with a
# vgatherqpd using the 64-bit column indices directly.

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V entry:
    #   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
    #   r8 = val, r9 = x, [rsp+8] = y
    push %r12
    push %r13
    push %r14

    mov %rcx, %r12              # col base pointer (callee-saved reg)
    mov %r8,  %r13              # val base pointer (callee-saved reg)
    mov 32(%rsp), %r14          # y pointer (ret addr + 3 saved regs)

    vpcmpeqd %xmm4, %xmm4, %xmm4    # gather mask: all ones

.Lrow_loop:
    mov  (%rdx), %rax           # rowptr[i]   : start index
    mov  8(%rdx), %r11          # rowptr[i+1] : end index
    add  $16, %rdx              # advance rowptr
    lea  (%r12,%rax,8), %rcx    # col  + start
    lea  (%r13,%rax,8), %r8     # val  + start
    sub  %rax, %r11             # nnz of this row
    vpxor %xmm0, %xmm0, %xmm0   # accumulator = 0

    # ---- process pairs of nonzeros ----
    mov  %r11, %r10
    shr  $1, %r10
    jz   .Lscalar_check

.Lpair:
    vmovupd (%rcx), %xmm2       # two long column indices
    vmovupd (%r8),  %xmm3       # two values
    add  $16, %rcx
    add  $16, %r8

    # gather x[col[k]], x[col[k+1]] into xmm5
    # AT&T form: mask first, memory (base r9, index xmm2 scaled 8), dest last
    vgatherqpd %xmm4, (%r9,%xmm2,8), %xmm5

    vmulpd %xmm3, %xmm5, %xmm5  # val * x[col]
    vaddpd %xmm5, %xmm0, %xmm0  # accumulate
    dec  %r10
    jnz  .Lpair

.Lscalar_check:
    # ---- odd leftover nonzero ----
    test $1, %r11
    jz   .Lstore
    mov  (%rcx), %rax           # column index
    movsd (%r8), %xmm6          # value
    mulsd (%r9,%rax,8), %xmm6   # value * x[col]
    addsd %xmm6, %xmm0

.Lstore:
    # horizontal sum: result in low lane of xmm0
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%r14)        # y[i] = sum
    add  $8, %r14

    dec  %rdi
    jnz  .Lrow_loop

    pop %r14
    pop %r13
    pop %r12
    ret

    .size spmv, .-spmv
