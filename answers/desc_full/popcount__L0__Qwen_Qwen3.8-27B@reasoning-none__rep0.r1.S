# popcount(long n, const unsigned long *a, long *counts)
# System V AMD64 ABI:
#   rdi = n
#   rsi = a
#   rdx = counts

    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers we use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12     # r12 = n
    mov %rsi, %r13     # r13 = a
    mov %rdx, %r14     # r14 = counts
    xor %r15, %r15     # r15 = i = 0

    cmp $0, %r12
    jle .Lpopcount_done

.Lpopcount_loop:
    # Load a[i] into rax
    mov (%r13, %r15, 8), %rax
    
    # Count set bits in rax
    # Use: while (v) { v &= v-1; count++; }
    xor %rbx, %rbx     # rbx = count = 0
    test %rax, %rax
    jz .Lpopcount_store

.Lpopcount_inner:
    # rax = rax & (rax - 1)
    mov %rax, %rcx
    dec %rcx
    and %rcx, %rax
    inc %rbx
    test %rax, %rax
    jnz .Lpopcount_inner

.Lpopcount_store:
    mov %rbx, (%r14, %r15, 8)
    inc %r15
    cmp %r15, %r12
    jl .Lpopcount_loop

.Lpopcount_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size popcount, .-popcount
