.text
.globl spmv
.type spmv, @function

spmv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load y from stack (after 5 pushes, offset = 8 + 5*8 = 48)
    movq    48(%rsp), %r10

    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8, %r15           # val
    movq    %r9, %rbx           # x

    xorl    %ecx, %ecx          # i = 0 (row index)

.L_row_loop:
    cmpq    %r12, %rcx          # i >= nrows ?
    jge     .L_done

    # Load start = rowptr[i] and end = rowptr[i+1]
    movq    (%r13,%rcx,8), %rax   # start
    movq    8(%r13,%rcx,8), %rdx  # end

    # sum = 0.0
    xorpd   %xmm0, %xmm0

    # j = start
    movq    %rax, %rsi

    # If start >= end, row is empty -> store 0
    cmpq    %rdx, %rsi
    jge     .L_store

.L_nz_loop:
    # Load col[j]
    movq    (%r14,%rsi,8), %rdi
    # Load val[j]
    movsd   (%r15,%rsi,8), %xmm1
    # Load x[col[j]]
    movsd   (%rbx,%rdi,8), %xmm2
    # sum += val[j] * x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi                # j++
    cmpq    %rdx, %rsi
    jl      .L_nz_loop

.L_store:
    # y[i] = sum
    movsd   %xmm0, (%r10,%rcx,8)

    incq    %rcx                # i++
    jmp     .L_row_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
