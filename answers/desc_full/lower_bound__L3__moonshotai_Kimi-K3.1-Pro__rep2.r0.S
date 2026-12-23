    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx                    # Preserve callee-saved scratch register

.Lnext_key:
    movq    (%rcx), %r9             # r9 = current key
    xorl    %eax, %eax              # rax = lo = 0
    movq    %rdi, %r10              # r10 = hi = n

    .p2align 4
.Lsearch:
    cmpq    %r10, %rax
    jae     .Lfound                 # Search ends when lo == hi

    # mid = lo + (hi - lo) / 2, avoiding lo + hi overflow
    movq    %r10, %r11
    subq    %rax, %r11
    shrq    %r11
    addq    %rax, %r11              # r11 = mid

    leaq    1(%r11), %rbx           # Candidate lo = mid + 1

    # Signed comparison of sorted[mid] with the key.
    # If sorted[mid] < key:  lo = mid + 1
    # Otherwise:             hi = mid
    cmpq    %r9, (%rsi,%r11,8)
    cmovl   %rbx, %rax
    cmovge  %r11, %r10
    jmp     .Lsearch

.Lfound:
    movq    %rax, (%r8)             # Store lower-bound position
    addq    $8, %rcx                # Next key
    addq    $8, %r8                 # Next output slot
    decq    %rdx
    jne     .Lnext_key

    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
