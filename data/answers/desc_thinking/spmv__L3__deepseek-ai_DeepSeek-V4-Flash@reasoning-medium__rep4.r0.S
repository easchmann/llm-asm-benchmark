    .text
    .globl spmv
    .type spmv, @function
spmv:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved or caller-saved registers (no function calls)
    movq    %rdi, %r12          # nrows
    movq    %rsi, %r13          # ncols (unused in scalar version)
    movq    %rdx, %r14          # rowptr
    movq    %rcx, %r15          # col
    movq    %r8,  %rbx          # val
    movq    %r9,  %r10          # x
    movq    16(%rbp), %r11      # y (7th argument on stack)

    xorq    %r8, %r8            # i = 0

.Lrow_loop:
    cmpq    %r12, %r8
    jge     .Ldone              # if i >= nrows, finish

    # Compute rowptr[i] and rowptr[i+1]
    leaq    (%r14,%r8,8), %rdx  # &rowptr[i]
    movq    (%rdx), %rsi        # start = rowptr[i]
    movq    8(%rdx), %r9        # end = rowptr[i+1]

    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

    # If start >= end, row is empty -> store 0
    cmpq    %r9, %rsi
    jge     .Lstore_row

    movq    %rsi, %rcx          # j = start

.Linner_loop:
    # Load col[j] and val[j]
    movq    (%r15,%rcx,8), %rax # col[j] -> index
    movsd   (%rbx,%rcx,8), %xmm1 # val[j]

    # Load x[col[j]]
    movsd   (%r10,%rax,8), %xmm2

    # sum += val[j] * x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rcx
    cmpq    %r9, %rcx
    jl      .Linner_loop

.Lstore_row:
    # y[i] = sum
    movsd   %xmm0, (%r11,%r8,8)
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spmv, .-spmv
