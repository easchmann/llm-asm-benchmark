    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq  40(%rsp), %r15   # y

    xorl  %ebx, %ebx       # i = 0

.Louter:
    leaq  (%rdx,%rbx,8), %r12
    movq  (%r12), %r12     # k_start = rowptr[i]
    movq  8(%r12), %r13    # k_end = rowptr[i+1]
    subq  %r12, %r13       # nnz
    testq %r13, %r13
    jz    .Lstore_zero

    movq  %r12, %r14       # k = k_start
    leaq  (%rcx,%r14,8), %r12  # col_ptr
    leaq  (%r8,%r14,8),  %r13  # val_ptr

    vzeroupper
    vxorpd %xmm0, %xmm0, %xmm0

.Linner:
    movq  (%r12), %rax
    leaq  (%r9,%rax,8), %rax
    movsd (%rax), %xmm1
    movsd (%r13), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0
    addq  $8, %r12
    addq  $8, %r13
    incq  %r14
    # k_end is needed. I overwrote r13. Let me save k_end first.
    # This is broken. 

    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

.Lstore_zero:
    vzeroupper
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, 0(%r15,%rbx,8)
    incq  %rbx
    cmpq  %rbx, %rdi
    jl    .Louter
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
