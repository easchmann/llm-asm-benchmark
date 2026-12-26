    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # y is at [rbp+16] (after rbp push, return address is at [rbp+8], y at [rbp+16])
    movq  16(%rbp), %r10

    # Zero out y
    movq  $0, %rax
.Lzero_loop:
    cmpq  %rax, %rdi
    jle   .Lzero_done
    movq  $0, (%r10,%rax,8)
    incq  %rax
    jmp   .Lzero_loop
.Lzero_done:

    # i = 0
    xorl  %r12d, %r12d
.Lrow_loop:
    cmpq  %r12, %rdi
    jle   .Ldone

    # rowptr[i] and rowptr[i+1]
    movq  (%rdx,%r12,8), %r13
    movq  8(%rdx,%r12,8), %r14

    # if empty, skip
    cmpq  %r13, %r14
    je    .Lnext_row

    # k = rowptr[i]
    movq  %r13, %r15
.Lcol_loop:
    cmpq  %r14, %r15
    jge   .Lnext_row

    # j = col[k]
    movq  (%rcx,%r15,8), %rbx

    # y[i] += val[k] * x[j]
    movsd (%r8,%r15,8), %xmm0
    movsd (%r9,%rbx,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd (%r10,%r12,8), %xmm0
    movsd %xmm0, (%r10,%r12,8)

    incq  %r15
    jmp   .Lcol_loop

.Lnext_row:
    incq  %r12
    jmp   .Lrow_loop

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size spmv, .-spmv
