    .text
    .globl popcount
    .type popcount, @function
popcount:
    // Save registers that must be preserved per SysV
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments: rdi = n, rsi = a, rdx = counts
    // We will use rcx as a loop counter (i), r8 as a temporary
    movq    %rdi, %rcx          // rcx = n
    xorq    %r8, %r8            // i = 0

.Lloop:
    // Check if i >= n
    cmpq    %r8, %rcx
    jle     .Ldone

    // Load a[i] into rax
    movq    (%rsi,%r8,8), %rax  // rax = a[i]

    // Compute popcount using popcnt instruction (we can use it, not AVX-512)
    popcnt  %rax, %rax          // rax = popcount(rax)

    // Store result into counts[i]
    movq    %rax, (%rdx,%r8,8)

    // Increment i
    incq    %r8
    jmp     .Lloop

.Ldone:
    // Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size popcount, .-popcount
