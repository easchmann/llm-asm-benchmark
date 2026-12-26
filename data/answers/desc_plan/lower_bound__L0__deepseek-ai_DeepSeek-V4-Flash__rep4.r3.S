    .text
    .globl lower_bound

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Reserve 64 bytes for block buffer + align stack
    subq    $64, %rsp

    # Set up registers
    movq    %rsi, %r14              # r14 = sorted base
    movq    %rdi, %r15              # r15 = n
    movq    %rdx, %r13              # r13 = q
    movq    %rcx, %rbx              # rbx = keys base
    movq    %r8,  %r12              # r12 = idx base
    xorl    %r11d, %r11d            # r11 = t (loop counter)

block_loop:
    # Check if at least 8 keys remain: t + 8 <= q
    leaq    8(%r11), %rax
    cmpq    %r13, %rax
    jg      block_done

    # Process 8 keys (i=0..7)
    xorl    %ebp, %ebp              # rbp = i (0..7)
inner_block:
    cmpl    $8, %ebp
    jge     block_store

    # Load key
    movq    (%rbx,%rbp,8), %rdi

    # Binary search for this key
    xorl    %r8d, %r8d              # lo = 0
    movq    %r15, %r9               # hi = n

binary_search_inner:
    cmpq    %r9, %r8
    jge     search_done_inner

    leaq    (%r8,%r9), %rax         # mid = lo + hi
    shrq    $1, %rax                # mid >>= 1

    movq    (%r14,%rax,8), %rdx     # load sorted[mid]

    # Compare sorted[mid] < key ?
    cmpq    %rdi, %rdx              # sorted[mid] - key
    jge     else_branch_inner       # if sorted[mid] >= key, go to else

    incq    %rax                    # mid + 1
    movq    %rax, %r8               # lo = mid + 1
    jmp     binary_search_inner

else_branch_inner:
    movq    %rax, %r9               # hi = mid
    jmp     binary_search_inner

search_done_inner:
    movq    %r8, (%rsp,%rbp,8)      # store result to stack buffer
    incq    %rbp
    jmp     inner_block

block_store:
    # Store 8 results from stack buffer to idx using AVX2
    vmovdqu (%rsp), %ymm0
    vmovdqu %ymm0, (%r12)

    addq    $64, %rbx               # advance keys pointer by 8 * 8 bytes
    addq    $64, %r12               # advance idx pointer by 8 * 8 bytes
    addq    $8, %r11                # t += 8
    jmp     block_loop

block_done:
remainder_loop:
    cmpq    %r13, %r11
    jge     done

    movq    (%rbx), %rdi            # load key

    xorl    %r8d, %r8d              # lo = 0
    movq    %r15, %r9               # hi = n

binary_search_rem:
    cmpq    %r9, %r8
    jge     search_done_rem

    leaq    (%r8,%r9), %rax
    shrq    $1, %rax

    movq    (%r14,%rax,8), %rdx

    cmpq    %rdi, %rdx              # sorted[mid] - key
    jge     else_branch_rem

    incq    %rax
    movq    %rax, %r8
    jmp     binary_search_rem

else_branch_rem:
    movq    %rax, %r9
    jmp     binary_search_rem

search_done_rem:
    movq    %r8, (%r12)             # store result directly to idx

    addq    $8, %rbx
    addq    $8, %r12
    incq    %r11
    jmp     remainder_loop

done:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
