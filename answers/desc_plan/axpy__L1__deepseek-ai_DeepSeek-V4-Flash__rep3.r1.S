.globl axpy
axpy:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = x
    movq %rdx, %r14          # r14 = y

    xorq %r15, %r15          # r15 = index (start at 0)

    cmpq $4, %r12
    jl .scalar_loop          # n < 4, go straight to scalar

    # Vector loop: process groups of 4
    movq %r12, %rax
    shrq $2, %rax            # rax = n/4
    shlq $2, %rax            # rax = vector_end_index (n - n%4)

.vector_loop:
    vmovupd (%r13,%r15,8), %ymm1
    vmovupd (%r14,%r15,8), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r14,%r15,8)

    addq $4, %r15
    cmpq %rax, %r15
    jl .vector_loop

    # r15 now equals vector_end_index; fall through to scalar

.scalar_loop:
    cmpq %r12, %r15          # if r15 >= n, done
    jge .done

    movsd (%r13,%r15,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r14,%r15,8), %xmm1
    movsd %xmm1, (%r14,%r15,8)

    incq %r15
    jmp .scalar_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
