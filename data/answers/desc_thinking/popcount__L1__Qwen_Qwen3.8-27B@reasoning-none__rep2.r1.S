	.text
	.globl popcount
	.type popcount, @function

popcount:
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = a
    #   %rdx = counts
    #
    # We need to save rbp and any callee-saved registers we modify.
    # We'll use a loop with POPCNT.

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save parameters
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # a
    movq    %rdx, %r14    # counts
    movq    $0, %r15      # i = 0

.loop:
    cmpq    %r15, %r12
    jge     .done

    # Load a[i]
    movq    (%r13, %r15, 8), %rax

    # Count bits in rax
    popcntq %rax, %rax

    # Store to counts[i]
    movq    %rax, (%r14, %r15, 8)

    incq    %r15
    jmp     .loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size popcount, .-popcount
