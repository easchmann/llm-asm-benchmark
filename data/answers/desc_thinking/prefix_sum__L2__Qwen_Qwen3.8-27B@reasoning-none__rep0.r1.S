/*
 * prefix_sum: compute inclusive prefix sum
 * void prefix_sum(long n, const long *a, long *out)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = a
 *   rdx = out
 */

    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    // rdi = n
    // rsi = a
    // rdx = out

    // We only need to preserve rbp (frame pointer convention), though
    // we don't really need a frame here. We'll use callee-saved regs
    // if needed, but actually we can get away with just using
    // caller-saved registers for temporaries.
    //
    // Plan:
    //   r12 = a pointer
    //   r13 = out pointer
    //   r14 = n
    //   rax = running sum
    //
    // We need to save r12, r13, r14 since they are callee-saved.

    push   %rbp
    push   %r12
    push   %r13
    push   %r14

    mov    %rsi, %r12      // r12 = a
    mov    %rdx, %r13      // r13 = out
    mov    %rdi, %r14      // r14 = n

    xor    %rax, %rax      // rax = running sum = 0

.Lloop:
    // Load a[0] from r12
    mov    (%r12), %rcx

    // Update running sum
    add    %rcx, %rax

    // Store to out[0]
    mov    %rax, (%r13)

    // Advance pointers
    add    $8, %r12
    add    $8, %r13

    // Decrement n
    dec    %r14

    // Check if more to do
    jnz    .Lloop

.Ldone:
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    ret

    .size prefix_sum, .-prefix_sum
