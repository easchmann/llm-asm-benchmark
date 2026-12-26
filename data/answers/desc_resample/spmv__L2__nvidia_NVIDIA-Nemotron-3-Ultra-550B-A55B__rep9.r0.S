.section .text
.globl spmv
.type spmv, @function
spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers for safekeeping
    movq %rdi, %rbx      # nrows
    movq %rdx, %rbp      # rowptr
    movq %rcx, %r12      # col
    movq %r8,  %r13      # val
    movq %r9,  %r14      # x
    # y is the 7th argument, on the stack at 8(%rsp) before pushes.
    # After 6 pushes (48 bytes), it is at 56(%rsp).
    movq 56(%rsp), %r15  # y

    # Row loop index i = 0
    xorq %rsi, %rsi

.Lrow_loop:
    cmpq %rbx, %rsi
    jge .Ldone

    # Load row_start = rowptr[i], row_end = rowptr[i+1]
    movq (%rbp,%rsi,8), %rax       # rowptr[i]
    movq 8(%rbp,%rsi,8), %rdx      # rowptr[i+1]
    subq %rax, %rdx                # nnz = row_end - row_start

    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0
    # Inner loop index j = row_start
    movq %rax, %rcx

.Linner_loop:
    cmpq %rdx, %rcx
    jge .Lstore_row

    # Load column index col[j]
    movq (%r12,%rcx,8), %r8
    # Load value val[j]
    movsd (%r13,%rcx,8), %xmm1
    # Load x[col[j]]
    movsd (%r14,%r8,8), %xmm2
    # Multiply and accumulate
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rcx
    jmp .Linner_loop

.Lstore_row:
    # Store result y[i] = sum
    movsd %xmm0, (%r15,%rsi,8)
    incq %rsi
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
