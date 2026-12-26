.section .text
.p2align 4
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment (System V AMD64 ABI):
    # RDI = n, RSI = sorted, RDX = q, RCX = keys, R8 = idx
    movq    %rdi, %rbp        # %rbp = n (constant)
    movq    %rsi, %r12        # %r12 = sorted (base pointer)
    movq    %rdx, %r13        # %r13 = q (loop counter)
    movq    %rcx, %r14        # %r14 = keys (current key pointer)
    movq    %r8,  %r15        # %r15 = idx (current output pointer)

.Loop_keys:
    testq   %r13, %r13        # Check if q == 0
    jz      .Ldone

    movq    (%r14), %rax      # Load current key into %rax
    movq    %rbp, %rbx        # high = n
    xorl    %r9d, %r9d        # low = 0

.Lsearch_loop:
    cmpq    %r9, %rbx         # Compare high (rbx) and low (r9)
    jle     .Lsearch_done     # If high <= low, exit search (loop while low < high)

    leaq    (%r9,%rbx), %rcx  # mid = low + high
    shrq    %rcx              # mid /= 2 (unsigned shift, indices are non-negative)
    movq    (%r12,%rcx,8), %rdx  # val = sorted[mid]
    leaq    1(%rcx), %rsi     # %rsi = mid + 1
    cmpq    %rax, %rdx        # Compare val (rdx) with key (rax): val - key
    cmovl   %rsi, %r9         # If val < key (signed), low = mid + 1
    cmovge  %rcx, %rbx        # If val >= key (signed), high = mid
    jmp     .Lsearch_loop

.Lsearch_done:
    movq    %r9, (%r15)       # Store result (low) to idx
    addq    $8, %r14          # Advance keys pointer
    addq    $8, %r15          # Advance idx pointer
    decq    %r13              # Decrement q
    jnz     .Loop_keys        # Loop if q > 0

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lower_bound, .-lower_bound
