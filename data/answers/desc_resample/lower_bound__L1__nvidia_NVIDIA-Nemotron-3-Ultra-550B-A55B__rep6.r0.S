.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq   %rbx                    # Save callee-saved register
    movq    %rdx, %rbx              # RBX = q (number of queries)

    # Arguments:
    #   RDI = n
    #   RSI = sorted
    #   RCX = keys
    #   R8  = idx
    #   RBX = q (counter)

    testq   %rbx, %rbx
    jz      .Lend                   # q >= 1 per problem, but safe guard

.Louter_loop:
    movq    (%rcx), %rax            # Load current key
    xorq    %r9, %r9                # low = 0
    movq    %rdi, %r10              # high = n

    # Binary search: find smallest i such that i == n or sorted[i] >= key
    jmp     .Lbin_entry
.Lbin_loop:
    movq    %r9, %r11
    addq    %r10, %r11
    shrq    %r11                    # mid = (low + high) >> 1
    movq    (%rsi, %r11, 8), %rdx   # val = sorted[mid]
    cmpq    %rax, %rdx              # Compare val with key (signed)
    leaq    1(%r11), %rdx           # mid + 1
    cmovl   %rdx, %r9               # if val < key: low = mid + 1
    cmovge  %r11, %r10              # else: high = mid
.Lbin_entry:
    cmpq    %r9, %r10
    jl      .Lbin_loop

    movq    %r9, (%r8)              # Store result index
    addq    $8, %rcx                # Advance keys pointer
    addq    $8, %r8                 # Advance idx pointer
    decq    %rbx
    jnz     .Louter_loop

.Lend:
    popq    %rbx
    ret
.size lower_bound, .-lower_bound
