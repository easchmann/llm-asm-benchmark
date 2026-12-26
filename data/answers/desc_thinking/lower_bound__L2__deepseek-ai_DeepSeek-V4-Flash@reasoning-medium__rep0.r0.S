    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save callee-saved registers we will use
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq    %rdi, %r9           # r9 = n
    movq    %rdx, %r12          # r12 = q (loop counter)

.Lloop_keys:
    testq   %r12, %r12
    jz      .Ldone              # q == 0? (should not happen, but safe)

    movq    (%rcx), %r14        # key = *keys

    # Binary search: find lo = lower_bound of key in sorted[0..n)
    xorl    %r15d, %r15d        # lo = 0
    movq    %r9, %r13           # hi = n

.Lbsearch:
    cmpq    %r13, %r15          # lo < hi?
    jae     .Lbin_done

    movq    %r13, %rax
    subq    %r15, %rax
    shrq    $1, %rax            # (hi - lo) / 2
    addq    %r15, %rax          # mid = lo + (hi-lo)/2
    movq    %rax, %r11

    # Load sorted[mid]
    leaq    (%rsi,%r11,8), %r10
    movq    (%r10), %r10

    # Branchless update:
    #   hi = mid (candidate)
    #   if (sorted[mid] < key) lo = mid+1
    movq    %r11, %r13          # hi = mid
    leaq    1(%r11), %rax       # mid + 1
    cmpq    %r14, %r10          # compare sorted[mid] with key
    cmovl   %rax, %r15          # if less, lo = mid+1

    jmp     .Lbsearch

.Lbin_done:
    movq    %r15, (%r8)         # *idx = lo

    addq    $8, %rcx            # keys++
    addq    $8, %r8             # idx++
    decq    %r12                # q--
    jmp     .Lloop_keys

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
