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
    subq    $64, %rsp               # Reserve 64 bytes for block output buffer

    # Set up registers
    movq    %rsi, %r14              # r14 = sorted base
    movq    %rdi, %r15              # r15 = n
    movq    %rdx, %r13              # r13 = q
    movq    %rcx, %rbx              # rbx = keys base
    movq    %r8,  %r12              # r12 = idx base
    xorl    %r11d, %r11d            # r11 = t (loop counter)

    # Outer loop: process blocks of 8 keys
block_loop:
    # Check if at least 8 keys remain
    leaq    8(%r11), %rax
    cmpq    %r13, %rax
    jg      block_done

    # Process 8 keys for this block
    xorl    %ebp, %ebp              # i = 0 (key index within block)

inner_block:
    cmpl    $8, %ebp
    jge     block_store

    # Load current key
    movq    (%rbx,%rbp,8), %rdi     # key = keys[t+i]
    
    # Scalar binary search
    xorl    %r8d, %r8d              # lo = 0
    movq    %r15, %r9               # hi = n

binary_search_inner:
    cmpq    %r9, %r8
    jge     search_done_inner

    # mid = (lo + hi) >> 1
    leaq    (%r8,%r9), %rax
    shrq    $1, %rax

    # Load sorted[mid]
    movq    (%r14,%rax,8), %rdx

    # Compare sorted[mid] < key
    cmpq    %rdx, %rdi
    jle     else_branch_inner

    # sorted[mid] < key: lo = mid + 1
    incq    %rax
    movq    %rax, %r8
    jmp     binary_search_inner

else_branch_inner:
    # sorted[mid] >= key: hi = mid
    movq    %rax, %r9
    jmp     binary_search_inner

search_done_inner:
    # Store result into stack buffer
    movq    %r8, (%rsp,%rbp,8)
    incq    %rbp
    jmp     inner_block

block_store:
    # Load 8 results into ymm0 and store to idx
    vmovdqu (%rsp), %ymm0
    vmovdqu %ymm0, (%r12)

    # Advance pointers and counter
    addq    $64, %rbx               # keys += 8
    addq    $64, %r12               # idx += 8
    addq    $8, %r11                # t += 8
    jmp     block_loop

block_done:
    # Handle remainder keys (less than 8)
remainder_loop:
    cmpq    %r13, %r11
    jge     done

    # Load current key
    movq    (%rbx), %rdi

    # Scalar binary search
    xorl    %r8d, %r8d              # lo = 0
    movq    %r15, %r9               # hi = n

binary_search_rem:
    cmpq    %r9, %r8
    jge     search_done_rem

    # mid = (lo + hi) >> 1
    leaq    (%r8,%r9), %rax
    shrq    $1, %rax

    # Load sorted[mid]
    movq    (%r14,%rax,8), %rdx

    # Compare sorted[mid] < key
    cmpq    %rdx, %rdi
    jle     else_branch_rem

    # sorted[mid] < key: lo = mid + 1
    incq    %rax
    movq    %rax, %r8
    jmp     binary_search_rem

else_branch_rem:
    # sorted[mid] >= key: hi = mid
    movq    %rax, %r9
    jmp     binary_search_rem

search_done_rem:
    # Store result
    movq    %r8, (%r12)

    # Advance pointers and counter
    addq    $8, %rbx
    addq    $8, %r12
    incq    %r11
    jmp     remainder_loop

done:
    # Restore stack and callee-saved registers
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
