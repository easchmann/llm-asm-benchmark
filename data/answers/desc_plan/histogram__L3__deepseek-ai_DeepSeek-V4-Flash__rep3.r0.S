.globl histogram

.text

histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = data
    movq %rdx, %r14        # r14 = nbins
    movq %rcx, %r15        # r15 = hist

    # ---- Loop 1: Initialize hist to zero (scalar, no SIMD needed for simplicity) ----
    xorq %rbx, %rbx            # rbx = 0 (index)
init_loop:
    cmpq %r14, %rbx            # if (rbx >= nbins) done
    jge init_done

    movq $0, (%r15, %rbx, 8)   # hist[rbx] = 0
    incq %rbx
    jmp init_loop

init_done:

    # ---- Loop 2: Count data elements ----
    xorq %rbx, %rbx            # rbx = 0 (index into data)
count_loop:
    cmpq %r12, %rbx            # if (rbx >= n) done
    jge count_done

    movq (%r13, %rbx, 8), %rcx # rcx = data[rbx]
    addq $1, (%r15, %rcx, 8)   # hist[rcx]++

    incq %rbx
    jmp count_loop

count_done:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
