.globl spmv
.text

spmv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments into callee-saved registers
    movq    %rdi, %rbp          # nrows
    movq    %rdx, %rbx          # rowptr
    movq    %rcx, %r13          # col
    movq    %r8,  %r14          # val
    movq    %r9,  %r15          # x
    movq    56(%rsp), %r12      # y (after 6 pushes: original rsp+8, now +56)

    # Outer loop over rows
    xorl    %edi, %edi          # row index = 0
.Lrow_loop:
    cmpq    %rbp, %rdi
    jge     .Ldone

    # Load start and end from rowptr
    movq    (%rbx,%rdi,8), %rsi     # start = rowptr[row]
    movq    8(%rbx,%rdi,8), %rdx    # end   = rowptr[row+1]

    # If empty row, set y[row] = 0
    cmpq    %rdx, %rsi
    jne     .Lhas_nonzero
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12,%rdi,8)
    jmp     .Lnext_row

.Lhas_nonzero:
    # Initialize accumulator to 0
    xorpd   %xmm0, %xmm0

    # Inner loop: k = start .. end-1
    movq    %rsi, %rcx          # k = start
.Linner:
    cmpq    %rdx, %rcx
    jge     .Lstore_row

    # column index = col[k]
    movq    (%r13,%rcx,8), %rax
    # load x[col] into xmm1
    movsd   (%r15,%rax,8), %xmm1
    # load val[k] into xmm2
    movsd   (%r14,%rcx,8), %xmm2
    # acc += val[k] * x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    jmp     .Linner

.Lstore_row:
    movsd   %xmm0, (%r12,%rdi,8)

.Lnext_row:
    incq    %rdi
    jmp     .Lrow_loop

.Ldone:
    # Epilogue: restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .note.GNU-stack,"",@progbits
