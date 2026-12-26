    .text
    .globl spmv
spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load y pointer from stack (arg7 at rsp+48 after 5 pushes)
    movq    48(%rsp), %r14

    # Copy rowptr to r12, x to r13
    movq    %rdx, %r12
    movq    %r9, %r13

    # Outer loop: i = 0
    xorl    %ebx, %ebx          # i = 0

.Louter_loop:
    cmpq    %rdi, %rbx          # i < nrows ?
    jae     .Ldone

    # start = rowptr[i]
    movq    (%r12,%rbx,8), %r10
    # end = rowptr[i+1]
    movq    8(%r12,%rbx,8), %r11

    # Check if row is empty
    cmpq    %r11, %r10
    je      .Lempty_row

    # Initialize sum = 0.0 in xmm0
    xorpd   %xmm0, %xmm0

    # Inner loop: k from r10 to r11-1
    movq    %r10, %rax          # k = start

.Linner_loop:
    cmpq    %r11, %rax
    jae     .Lstore_row

    # load col index
    movq    (%rcx,%rax,8), %rdx
    # load x[col]
    movsd   (%r13,%rdx,8), %xmm1
    # load val and multiply
    mulsd   (%r8,%rax,8), %xmm1
    # accumulate
    addsd   %xmm1, %xmm0

    incq    %rax
    jmp     .Linner_loop

.Lstore_row:
    # store sum to y[i]
    movsd   %xmm0, (%r14,%rbx,8)
    jmp     .Lnext_row

.Lempty_row:
    # y[i] = 0.0
    movq    $0, (%r14,%rbx,8)

.Lnext_row:
    incq    %rbx
    jmp     .Louter_loop

.Ldone:
    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
