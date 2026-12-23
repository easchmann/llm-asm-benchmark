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
    subq    $72, %rsp               # Reserve 64 bytes + align to 32 (push 6 regs = 48 bytes, +8 return = 56, sub 72 → 128? no, let's just align)

    # We need 64 bytes for buffer. Current rsp after pushes is 8*6=48 below original. sub 64 → 112, but that's not 16-aligned. Let's do sub 80 → 128.
    addq    $8, %rsp                # undo first sub, then sub 80
    subq    $80, %rsp               # now 128 bytes below original rsp, aligned to 16 (but we want 32 for vmovdqu? actually vmovdqu doesn't need alignment)

    # Set up registers
    movq    %rsi, %r14              # r14 = sorted base
    movq    %rdi, %r15              # r15 = n
    movq    %rdx, %r13              # r13 = q
    movq    %rcx, %rbx              # rbx = keys base
    movq    %r8,  %r12              # r12 = idx base
    xorl    %r11d, %r11d            # r11 = t

block_loop:
    leaq    8(%r11), %rax
    cmpq    %r13, %rax
    jg      block_done

    # Process 8 keys (i=0..7)
    xorl    %ebp, %ebp
inner_block:
    cmpl    $8, %ebp
    jge     block_store

    # Load key
    movq    (%rbx,%rbp,8), %rdi

    # Binary search
    xorl    %r8d, %r8d
    movq    %r15, %r9

binary_search_inner:
    cmpq    %r9, %r8
    jge     search_done_inner

    leaq    (%r8,%r9), %rax
    shrq    $1, %rax

    movq    (%r14,%rax,8), %rdx

    # if sorted[mid] < key → lo=mid+1 else hi=mid
    cmpq    %rdi, %rdx            # sorted[mid] < key?
    jge     else_branch_inner     # if sorted[mid] >= key, go else

    incq    %rax
    movq    %rax, %r8
    jmp     binary_search_inner

else_branch_inner:
    movq    %rax, %r9
    jmp     binary_search_inner

search_done_inner:
    movq    %r8, (%rsp,%rbp,8)
    incq    %rbp
    jmp     inner_block

block_store:
    # store 8 results from stack buffer to idx
    vmovdqu (%rsp), %ymm0
    vmovdqu %ymm0, (%r12)

    addq    $64, %rbx
    addq    $64, %r12
    addq    $8, %r11
    jmp     block_loop

block_done:
remainder_loop:
    cmpq    %r13, %r11
    jge     done

    movq    (%rbx), %rdi

    xorl    %r8d, %r8d
    movq    %r15, %r9

binary_search_rem:
    cmpq    %r9, %r8
    jge     search_done_rem

    leaq    (%r8,%r9), %rax
    shrq    $1, %rax

    movq    (%r14,%rax,8), %rdx

    cmpq    %rdi, %rdx
    jge     else_branch_rem

    incq    %rax
    movq    %rax, %r8
    jmp     binary_search_rem

else_branch_rem:
    movq    %rax, %r9
    jmp     binary_search_rem

search_done_rem:
    movq    %r8, (%r12)

    addq    $8, %rbx
    addq    $8, %r12
    incq    %r11
    jmp     remainder_loop

done:
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
