.section .text
.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Load arguments into callee-saved registers
    # After 6 pushes, stack offset to 7th argument (y) is 56(%rsp)
    movq    %rdi, %r12          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8,  %r15          # val
    movq    %r9,  %rbx          # x
    movq    56(%rsp), %rbp      # y

    # Outer loop over rows i = 0 .. nrows-1
    xorq    %rdi, %rdi          # i = 0
.Lrow_loop:
    cmpq    %r12, %rdi
    jge     .Lrow_done

    # Load row start and end indices
    movq    (%r13, %rdi, 8), %rax       # rowptr[i]
    movq    8(%r13, %rdi, 8), %rcx      # rowptr[i+1]

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Skip inner loop if row is empty
    cmpq    %rax, %rcx
    je      .Lstore_result

    # Inner loop over nonzeros in row i
    movq    %rax, %rsi          # j = start
.Linner_loop:
    # Load column index
    movq    (%r14, %rsi, 8), %rdx
    # Load matrix value
    movsd   (%r15, %rsi, 8), %xmm1
    # Load x[column]
    movsd   (%rbx, %rdx, 8), %xmm2
    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    cmpq    %rcx, %rsi
    jne     .Linner_loop

.Lstore_result:
    # Store y[i] = accumulator
    movsd   %xmm0, (%rbp, %rdi, 8)

    incq    %rdi
    jmp     .Lrow_loop

.Lrow_done:
    # Restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
