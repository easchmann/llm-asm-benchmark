// popcount.S
// void popcount(long n, const unsigned long *a, long *counts)
// System V AMD64 calling convention:
//   rdi = n
//   rsi = a
//   rdx = counts

    .text
    .globl popcount
    .type popcount, @function
popcount:
    // Prologue not needed; we don't modify rbp or rsp except for pushes/pops we'll do temporarily.

    // Handle n=0? Given n>=1, but keep safe.
    test %rdi, %rdi
    jle .Ldone

    // Save callee-saved registers we use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // rbx = i (loop counter)
    // r12 = pointer to a
    // r13 = pointer to counts
    // r14 = n
    // r15 = temporary for popcount accumulation

    mov %rdi, %r14          // n
    mov %rsi, %r12          // a
    mov %rdx, %r13          // counts
    xor %ebx, %ebx          // i = 0

.Lloop:
    // Load v = a[i]
    mov (%r12,%rbx,8), %rax
    // Count bits using the standard v & (v-1) loop
    xor %r15d, %r15d        // c = 0
.Lcount:
    test %rax, %rax
    jz .Lstore
    lea -1(%rax), %rcx      // tmp = v - 1
    and %rcx, %rax          // v &= v-1
    inc %r15d               // c++
    jmp .Lcount
.Lstore:
    mov %r15, (%r13,%rbx,8) // counts[i] = c
    inc %rbx                // i++
    cmp %r14, %rbx
    jl .Lloop

    // Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Ldone:
    ret
    .size popcount, .-popcount
