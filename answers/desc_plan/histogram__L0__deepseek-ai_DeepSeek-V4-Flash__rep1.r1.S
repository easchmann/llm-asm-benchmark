.globl histogram
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # data
    movq %rdx, %r14          # nbins
    movq %rcx, %r15          # hist

    # ---- Zero the histogram ----
    movq %r14, %r8           # remaining bins to zero
    movq %r15, %rax          # pointer into hist

    # If nbins < 8, skip vector loop
    cmpq $8, %r8
    jl  .Lzero_remainder

    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vector:
    vmovdqu %ymm0, (%rax)
    addq $32, %rax
    subq $8, %r8
    cmpq $8, %r8
    jge .Lzero_vector

.Lzero_remainder:
    testq %r8, %r8
    jle .Lcount_start
.Lzero_scalar:
    movq $0, (%rax)
    addq $8, %rax
    decq %r8
    jnz .Lzero_scalar

.Lcount_start:
    # ---- Counting pass ----
    movq %r12, %rax          # n loop counter
    testq %rax, %rax
    jle .Ldone

.Lcount_loop:
    movq (%r13), %rbx        # data[i]
    incq (%r15, %rbx, 8)     # hist[data[i]]++
    addq $8, %r13
    decq %rax
    jnz .Lcount_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
