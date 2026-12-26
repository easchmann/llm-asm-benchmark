# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
#
# void prefix_sum(long n, const long *a, long *out)
#
# Arguments (System V):
#   %rdi = n
#   %rsi = a (const long *)
#   %rdx = out (long *)

    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Save n
    movq    %rdi, %rcx          # %rcx = loop counter i (elements processed)
    movq    %rsi, %r8           # %r8 = pointer to current a
    movq    %rdx, %r9           # %r9 = pointer to current out

    # Initialize scalar carry to 0
    xorq    %rax, %rax

    # If n <= 0, just return
    testq   %rdi, %rdi
    jle     .Ldone

.Lscalar_loop:
    # Process elements one at a time
    cmpq    %rcx, %rdi
    jge     .Ldone

    # Load a[i]
    movq    (%r8), %r10

    # Add carry
    addq    %rax, %r10

    # Store to out[i]
    movq    %r10, (%r9)

    # Update carry
    movq    %r10, %rax

    # Advance
    incq    %rcx
    addq    $8, %r8
    addq    $8, %r9

    jmp     .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
