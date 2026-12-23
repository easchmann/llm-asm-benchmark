    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # Parameters:
    # %rdi = n
    # %rsi = a
    # %rdx = out

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Load parameters
    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r13      # r13 = a
    movq    %rdx, %r12      # r12 = out

    # Check if n is small enough to use a simple scalar loop
    # We'll use a simple approach: scalar loop with running sum
    # This is straightforward and correct for all n >= 1

    # s = 0
    movq    $0, %rbx         # rbx = running sum s

    # Pointer to start of a
    movq    %r13, %rax       # rax = current pointer into a
    # Pointer to start of out
    movq    %r12, %rcx       # rcx = current pointer into out

    # Loop counter
    movq    %r14, %rdi       # rdi = remaining count

.loop:
    movq    (%rax), %rdx     # rdx = a[i]
    addq    %rdx, %rbx       # s += a[i]
    movq    %rbx, (%rcx)     # out[i] = s
    addq    $8, %rax         # rax += 8
    addq    $8, %rcx         # rcx += 8
    decq    %rdi
    jne     .loop

    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size prefix_sum, .-prefix_sum
