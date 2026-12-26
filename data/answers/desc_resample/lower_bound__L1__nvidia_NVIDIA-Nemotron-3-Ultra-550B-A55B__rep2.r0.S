.section .text
.global lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # Preserve arguments in callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # sorted
    # %rdx = q (loop counter)
    # %rcx = keys
    # %r8  = idx

    testq   %rdx, %rdx
    jz      .Ldone

.Lquery_loop:
    # Load current key
    movq    (%rcx), %r9         # key = keys[t]

    # Branchless binary search for lower bound
    xorq    %rbx, %rbx          # low = 0
    movq    %r12, %rbp          # high = n

    jmp     .Lbs_cond

.Lbs_loop:
    movq    %rbx, %rax
    addq    %rbp, %rax
    shrq    $1, %rax            # mid = (low + high) / 2

    movq    (%r13,%rax,8), %r10 # sorted[mid]

    cmpq    %r9, %r10           # compare sorted[mid] with key (signed)
    leaq    1(%rax), %r11       # mid + 1

    cmovlq  %r11, %rbx          # if sorted[mid] < key: low = mid + 1
    cmovgeq %rax, %rbp          # if sorted[mid] >= key: high = mid

.Lbs_cond:
    cmpq    %rbx, %rbp
    jl      .Lbs_loop

    # Store result
    movq    %rbx, (%r8)         # idx[t] = low

    # Advance to next query
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lquery_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
