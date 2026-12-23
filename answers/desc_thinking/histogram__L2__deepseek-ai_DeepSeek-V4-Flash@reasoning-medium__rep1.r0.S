    .text
    .globl histogram
# void histogram(long n, const long *data, long nbins, long *hist)
histogram:
    # Save callee-saved registers we intend to use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Preserve arguments in callee-saved registers
    movq %rdi, %r12      # n
    movq %rsi, %r13      # data
    movq %rdx, %r14      # nbins
    movq %rcx, %r15      # hist

    # Zero out hist[0..nbins-1]
    movq %r15, %rdi      # destination
    movq %r14, %rcx      # number of 8-byte elements
    xorl %eax, %eax      # zero value
    rep stosq            # memset(hist, 0, nbins*8)

    # Prepare for counting loop
    movq %r13, %rsi      # data pointer
    movq %r15, %rdi      # hist base
    movq %r12, %rcx      # n

    # Process in chunks of 4
    movq %rcx, %r8
    shrq $2, %r8         # r8 = n/4
    je  .Lremainder      # if n < 4, skip unrolled loop

.Lunrolled:
    # Load four data indices
    movq 0(%rsi), %rax
    movq 8(%rsi), %rbx
    movq 16(%rsi), %r9
    movq 24(%rsi), %r10
    addq $32, %rsi

    # Increment each histogram bin
    incq (%rdi,%rax,8)
    incq (%rdi,%rbx,8)
    incq (%rdi,%r9,8)
    incq (%rdi,%r10,8)

    decq %r8
    jnz .Lunrolled

.Lremainder:
    # Handle remaining 0..3 elements
    andq $3, %rcx        # rcx = n % 4
    jz .Ldone

.Lremainder_loop:
    movq 0(%rsi), %rax
    addq $8, %rsi
    incq (%rdi,%rax,8)
    decq %rcx
    jnz .Lremainder_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
