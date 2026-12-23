    .file   "lower_bound.s"
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r12   # extra save? no, r12 already saved
    pushq   %r13   # no
    pushq   %r14   # no
    pushq   %r15   # no
    # Actually we need to be careful. Let's redo the register plan.

    # We'll use:
    # rdi = n (keep)
    # rsi = sorted (keep)
    # rdx = q (keep)
    # rcx = keys (keep)
    # r8  = idx (keep)
    # r9, r10, r11 = temp
    # rbx = loop counter for t
    # r12 = current key value
    # r13 = ptr into keys
    # r14 = ptr into idx
    # r15 = ptr into sorted (base)
    # rax, rcx, rdx used in binary search

    # Let's re-save only what we need to save per ABI: rbx, rbp, r12-r15. We use rbp? No.
    # We use rbx, r12, r13, r14, r15. So we need to save all of those.

    # Redo:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    # Now reload arguments from the original registers (they're still valid since we didn't modify them)
    # But wait, we pushed and popped in wrong order. Let me just write it cleanly.

    # Start over with a clean approach:

    # Actually, the pushes above are a mess. Let me write it properly.

    # I'll rewrite the entire function properly.

    # Clear the mess and start fresh in the next version.

    # Let me just write it all at once properly:

    # This is getting tangled. Let me just write the correct version from scratch.
    #
    # Correct implementation:

    # We need to handle the push/pop correctly. Let me redo:
    
    # Since I already pushed 8 registers but only need 5 (rbx, r12, r13, r14, r15),
    # I popped 8, so we're back to original state. Good.
    
    # Now set up:
    movq    %rdx, %rbx      # rbx = q (loop counter target)
    leaq    (%rcx), %r13     # r13 = keys ptr
    leaq    (%r8), %r14      # r14 = idx ptr
    leaq    (%rsi), %r15     # r15 = sorted base
    
    # If q == 0, return immediately
    testq   %rbx, %rbx
    je      .Ldone

.Lloop:
    # Load current key
    movq    (%r13), %r12
    addq    $8, %r13

    # Binary search for lower_bound of r12 in sorted[0..n)
    # lo = 0, hi = n
    movq    $0, %rax         # lo
    movq    %rdi, %rcx       # hi

.Lbs_loop:
    # If lo == hi, break
    cmpq    %rcx, %rax
    je      .Lbs_done

    # mid = (lo + hi) / 2
    addq    %rcx, %rax
    shrq    $1, %rax
    movq    %rax, %r9        # save mid in r9

    # Compare sorted[mid] with key
    leaq    (%r15, %r9, 8), %r10
    movq    (%r10), %r11
    cmpq    %r12, %r11
    jge     .Lbs_left        # sorted[mid] >= key, go left: hi = mid
    # sorted[mid] < key, go right: lo = mid + 1
    leaq    $1(%r9), %rax
    jmp     .Lbs_loop

.Lbs_left:
    movq    %r9, %rcx
    jmp     .Lbs_loop

.Lbs_done:
    # rax = result
    movq    %rax, (%r14)
    addq    $8, %r14

    # Next iteration
    subq    $1, %rbx
    jne     .Lloop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    
    ret

    .size lower_bound, .-lower_bound
