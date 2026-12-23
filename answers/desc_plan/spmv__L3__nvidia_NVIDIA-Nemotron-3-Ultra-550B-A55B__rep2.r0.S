.section .text
.global spmv
.type spmv, @function

spmv:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx      # nrows
    movq %rdx, %r12      # rowptr
    movq %rcx, %r13      # col
    movq %r8, %r14       # val
    movq %r9, %r15       # x
    # y is the 7th argument, at 56(%rsp) after 6 pushes (6*8=48 + return address 8)
    movq 56(%rsp), %rbp  # y

    # Outer loop: for i = 0 to nrows-1
    xorq %rax, %rax      # i = 0

outer_loop:
    cmpq %rbx, %rax
    jge outer_done

    # Load rowptr[i] and rowptr[i+1]
    movq (%r12,%rax,8), %rcx      # rowptr[i] -> start index
    movq 8(%r12,%rax,8), %rdx     # rowptr[i+1] -> end index

    # Initialize accumulator to 0
    xorpd %xmm0, %xmm0

    # Check if row is empty
    cmpq %rdx, %rcx
    jge inner_done

inner_loop:
    cmpq %rdx, %rcx
    jge inner_done

    # Load column index
    movq (%r13,%rcx,8), %rsi      # col[j]
    # Load value
    movsd (%r14,%rcx,8), %xmm1    # val[j]
    # Load x[col[j]]
    movsd (%r15,%rsi,8), %xmm2    # x[col[j]]

    # Multiply and accumulate
    mulsd %xmm1, %xmm2            # xmm2 = val[j] * x[col[j]]
    addsd %xmm2, %xmm0            # xmm0 += xmm2

    # Increment inner loop index
    incq %rcx
    jmp inner_loop

inner_done:
    # Store result y[i] = sum
    movsd %xmm0, (%rbp,%rax,8)

    # Increment outer loop index
    incq %rax
    jmp outer_loop

outer_done:
    # Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spmv, .-spmv
