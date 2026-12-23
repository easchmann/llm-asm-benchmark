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

    # Broadcast a to all 4 lanes for AVX2
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process groups of 4
    movq %r12, %rax
    shrq $2, %rax            # rax = n/4
    shlq $2, %rax            # rax = vector_end_index (n - n%4)

.vector_loop:
    vmovupd (%r13,%r15,8), %ymm1   # load x[i..i+3]
    vmovupd (%r14,%r15,8), %ymm2   # load y[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2 # ymm2 = ymm0*ymm1 + ymm2 = a*x + y
    vmovupd %ymm2, (%r14,%r15,8)   # store back

    addq $4, %r15
    cmpq %rax, %r15
    jl .vector_loop

    # Need to restore %xmm0 to original a for scalar loop
    # Actually, we can just keep it - the lower 64 bits still have a
    # But to be safe, we can re-load a from stack if needed
    # Since we didn't change rsp, a is still in the lower part of %xmm0
    # Actually, vbroadcastsd copied the value from xmm0 to all lanes, 
    # but xmm0 itself was not modified (AVX instructions don't modify the source operands)
    # So xmm0 still has a in its low 64 bits, which is what scandar loop needs.
    # Actually, wait - vbroadcastsd %xmm0, %ymm0 reads xmm0 and writes ymm0
    # The source is %xmm0 and destination is %ymm0, so this is fine.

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
