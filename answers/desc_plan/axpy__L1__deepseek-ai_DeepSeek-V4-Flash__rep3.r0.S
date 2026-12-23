.globl axpy
axpy:
    # Save callee-saved registers we will use
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = x
    movq %rdx, %r14          # r14 = y

    # If n < 4, skip vector loop
    cmpq $4, %r12
    jl .scalar_start

    # Vector loop: process n_vec = n / 4 groups
    movq %r12, %rax
    shrq $2, %rax            # rax = n / 4
    shlq $2, %rax            # rax = (n / 4) * 4  (vector end index)

    xorq %r15, %r15          # r15 = 0 (index)
.vector_loop:
    # Load 4 doubles from x and y
    vmovupd (%r13,%r15,8), %ymm1
    vmovupd (%r14,%r15,8), %ymm2
    # y = a*x + y
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r14,%r15,8)

    addq $4, %r15
    cmpq %rax, %r15
    jl .vector_loop

    # After vector loop, r15 = vector_end_index
    jmp .scalar_start

.scalar_start:
    # If index (r15) >= n, done
    cmpq %r15, %r12
    jle .done

.scalar_loop:
    # Load x[i], compute a*x[i] + y[i], store
    movsd (%r13,%r15,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r14,%r15,8), %xmm1
    movsd %xmm1, (%r14,%r15,8)

    incq %r15
    cmpq %r12, %r15
    jl .scalar_loop

.done:
    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
