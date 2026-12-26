.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx        # n
    movq    %rsi, %r12        # sorted
    movq    %rdx, %r13        # q
    movq    %rcx, %r14        # keys
    movq    %r8,  %r15        # idx

    # Outer loop over q queries
    testq   %r13, %r13
    jle     .Louter_done      # q >= 1 per spec, but safe

.Louter_loop:
    # Load current key
    movq    (%r14), %r9       # key = keys[t]

    # Binary search for lower bound
    xorq    %rax, %rax        # lo = 0
    movq    %rbx, %rdx        # hi = n
    jmp     .Lwhile_cond

.Lwhile_body:
    movq    %rdx, %rcx
    subq    %rax, %rcx        # rcx = hi - lo
    shrq    %rcx              # rcx = (hi - lo) / 2
    addq    %rax, %rcx        # rcx = mid
    movq    (%r12,%rcx,8), %r10   # r10 = sorted[mid]
    leaq    1(%rcx), %r11     # r11 = mid + 1
    cmpq    %r10, %r9         # compare sorted[mid] with key
    cmovl   %r11, %rax        # if sorted[mid] < key: lo = mid + 1
    cmovge  %rcx, %rdx        # else: hi = mid

.Lwhile_cond:
    cmpq    %rax, %rdx
    jg      .Lwhile_body      # while (lo < hi)

    # Store result
    movq    %rax, (%r15)      # idx[t] = lo

    # Advance to next query
    addq    $8, %r14
    addq    $8, %r15
    decq    %r13
    jnz     .Louter_loop

.Louter_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size lower_bound, .-lower_bound
