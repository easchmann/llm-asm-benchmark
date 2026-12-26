# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product:
#   for i in 0..nrows-1:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k]*x[col[k]]
#
# GNU assembler (AT&T syntax), System V AMD64 ABI.
# Uses AVX2 (incl. vgatherqpd for 64-bit column indices).

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument setup (rdi = nrows, kept as the row limit)
    movq    %rdx, %rbx              # rbx = rowptr
    movq    %rcx, %rbp              # rbp = col
    movq    %r8,  %r12              # r12 = val
    movq    %r9,  %r13              # r13 = x
    movq    56(%rsp), %r14          # r14 = y (7th arg: ret addr + 6 pushed regs)

    # Gather mask: all lanes active (set once, used for all gathers)
    vcmpeqps %ymm15, %ymm15, %ymm15

    xorl    %esi, %esi              # i = 0

.Lrow:
    cmpq    %rsi, %rdi              # i < nrows ?
    jle     .Ldone

    movq    (%rbx,%rsi,8), %r11     # k    = rowptr[i]
    movq    8(%rbx,%rsi,8), %r15    # kend = rowptr[i+1]

    vxorpd  %ymm4, %ymm4, %ymm4     # vector accumulator 1
    vxorpd  %ymm5, %ymm5, %ymm5     # vector accumulator 2
    vpxor   %xmm6, %xmm6, %xmm6     # scalar accumulator for the tail

    # ---- main loop: 8 nonzeros per iteration (two 4-lane gathers) ----
.Lblock8:
    leaq    8(%r11), %rax
    cmpq    %r15, %rax
    jg      .Ltail4

    vmovdqu   (%rbp,%r11,8),   %ymm2        # col[k .. k+3]
    vmovdqu   32(%rbp,%r11,8), %ymm3        # col[k+4 .. k+7]
    vgatherqpd %ymm0, (%r13,%ymm2,8), %ymm15 # x[col[k..k+3]]
    vgatherqpd %ymm1, (%r13,%ymm3,8), %ymm15 # x[col[k+4..k+7]]
    vmulpd    (%r12,%r11,8),   %ymm0, %ymm0 # val[k..k+3] * gathered
    vmulpd    32(%r12,%r11,8), %ymm1, %ymm1
    vaddpd    %ymm0, %ymm4, %ymm4
    vaddpd    %ymm1, %ymm5, %ymm5
    addq      $8, %r11
    jmp     .Lblock8

    # ---- 4 remaining nonzeros ----
.Ltail4:
    leaq    4(%r11), %rax
    cmpq    %r15, %rax
    jg      .Ltail

    vmovdqu   (%rbp,%r11,8), %ymm2
    vgatherqpd %ymm0, (%r13,%ymm2,8), %ymm15
    vmulpd    (%r12,%r11,8), %ymm0, %ymm0
    vaddpd    %ymm0, %ymm4, %ymm4
    addq      $4, %r11

    # ---- scalar tail: 0..3 nonzeros ----
.Ltail:
    cmpq    %r15, %r11
    jge     .Lreduce
    movq    (%rbp,%r11,8), %rax     # column index
    movsd   (%r13,%rax,8), %xmm0    # x[col[k]]
    mulsd   (%r12,%r11,8), %xmm0    # * val[k]
    addsd   %xmm0, %xmm6
    incq    %r11
    jmp     .Ltail

    # ---- horizontal reduction: y[i] = acc1 + acc2 + scalar tail ----
.Lreduce:
    vextractf128 $1, %ymm4, %xmm1
    vextractf128 $1, %ymm5, %xmm2
    vaddpd    %xmm1, %xmm4, %xmm4
    vaddpd    %xmm2, %xmm5, %xmm5
    vaddpd    %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm1       # high double of xmm4
    vaddsd    %xmm1, %xmm4, %xmm4
    vaddsd    %xmm6, %xmm4, %xmm4
    vmovsd    %xmm4, (%r14,%rsi,8)        # y[i]

    incq    %rsi
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   spmv, .-spmv
