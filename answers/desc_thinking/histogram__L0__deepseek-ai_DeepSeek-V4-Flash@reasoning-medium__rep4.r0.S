/*
 * void histogram(long n, const long *data, long nbins, long *hist)
 * System V AMD64 calling convention.
 */
.globl histogram
histogram:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # Save arguments in callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # data
    movq %rdx, %r14          # nbins
    movq %rcx, %r13          # hist

    # Zero out hist[0..nbins-1]
    cld                      # clear direction flag (increment)
    movq %r13, %rdi          # destination
    movq %r14, %rcx          # count
    xorl %eax, %eax          # zero
    rep stosq                # store 0 to nbins consecutive longs

    # Main histogram loop
    movq %r12, %rdi          # load data pointer
    movq %rbx, %rcx          # n
    testq %rcx, %rcx
    jz .Ldone

.Lloop:
    movq (%rdi), %rax        # value = *data
    incq (%r13, %rax, 8)     # hist[value]++
    addq $8, %rdi            # next data element
    decq %rcx
    jnz .Lloop

.Ldone:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
