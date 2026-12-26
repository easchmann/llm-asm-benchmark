    .text
    .globl histogram
    .type histogram, @function

histogram:
    # %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rcx, %r12    # r12 = hist
    movq %rsi, %r13    # r13 = data
    movq %rdi, %r14    # r14 = n
    movq %rdx, %r15    # r15 = nbins

    # Zero hist[0..nbins-1] using rep stosq
    movq %r12, %rdi
    movq %r15, %rcx
    xorl %eax, %eax
    rep stosq

    # Compute unroll counts
    movq %r14, %rbx
    andq $7, %rbx        # rbx = n % 8
    subq %rbx, %r14     # r14 = (n / 8) * 8
    shrq $3, %r14       # r14 = n / 8 (unrolled iterations)

    # Skip main loop if no full groups of 8
    testq %r14, %r14
    jz remainder_loop

    .align 4
main_loop:
    movq  0(%r13), %rax
    movq  8(%r13), %rcx
    movq 16(%r13), %rdx
    movq 24(%r13), %rsi
    movq 32(%r13), %r8
    movq 40(%r13), %r9
    movq 48(%r13), %r10
    movq 56(%r13), %r11

    incq (%r12, %rax, 8)
    incq (%r12, %rcx, 8)
    incq (%r12, %rdx, 8)
    incq (%r12, %rsi, 8)
    incq (%r12, %r8, 8)
    incq (%r12, %r9, 8)
    incq (%r12, %r10, 8)
    incq (%r12, %r11, 8)

    addq $64, %r13
    decq %r14
    jnz main_loop

remainder_loop:
    # Skip remainder loop if no remaining elements
    testq %rbx, %rbx
    jz done

remainder_body:
    movq (%r13), %rax
    incq (%r12, %rax, 8)
    addq $8, %r13
    decq %rbx
    jnz remainder_body

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size histogram, .-histogram
