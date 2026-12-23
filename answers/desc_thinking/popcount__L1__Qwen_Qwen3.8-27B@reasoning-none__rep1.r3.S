    .text
    .globl popcount
    .p2align 4

# void popcount(long n, const unsigned long *a, long *counts)
# System V ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

popcount:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12     # n
    movq %rsi, %r13     # a
    movq %rdx, %r14     # counts

    xorq %rbx, %rbx     # index = 0

.Lloop:
    cmpq %rbx, %r12
    jae .Ldone

    # Load one 64-bit element
    movq (%r13, %rbx, 8), %rax

    # Use popcnt instruction to count bits
    popcnt %rax, %rax

    # Store result
    movq %rax, (%r14, %rbx, 8)

    # Increment index
    incq %rbx
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
