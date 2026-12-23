    .text
    .globl histogram

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r15        # n
    movq %rsi, %r13        # data
    movq %rdx, %r12        # nbins
    movq %rcx, %r14        # hist

    # Zero out hist array using AVX2
    xorl %eax, %eax
    vpxor %ymm0, %ymm0, %ymm0

.zero_loop:
    cmpq %r12, %rax
    jge .zero_done

    # Check if at least 4 bins remain (32 bytes = 4 * 8 bytes)
    leaq 4(%rax), %r10
    cmpq %r12, %r10
    jg .zero_remainder

    # Store 32 zero bytes
    vmovdqu %ymm0, (%r14,%rax,8)
    addq $4, %rax
    jmp .zero_loop

.zero_remainder:
    # Handle remaining 0-3 bins with scalar stores
    movq $0, (%r14,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jl .zero_remainder

.zero_done:

    # Count occurrences - scalar loop unrolled by 4
    xorl %eax, %eax        # i = 0

.count_loop:
    # Check if at least 4 elements remain
    leaq 4(%rax), %r10
    cmpq %r15, %r10
    jg .count_remainder

    # Process 4 elements
    movq (%r13,%rax,8), %rbx
    incq (%r14,%rbx,8)

    movq 8(%r13,%rax,8), %rbx
    incq (%r14,%rbx,8)

    movq 16(%r13,%rax,8), %rbx
    incq (%r14,%rbx,8)

    movq 24(%r13,%rax,8), %rbx
    incq (%r14,%rbx,8)

    addq $4, %rax
    jmp .count_loop

.count_remainder:
    # Handle remaining 0-3 elements
    cmpq %r15, %rax
    jge .done

    movq (%r13,%rax,8), %rbx
    incq (%r14,%rbx,8)
    incq %rax
    jmp .count_remainder

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
