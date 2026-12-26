.globl lower_bound
lower_bound:
    # Save callee-saved registers we use
    pushq   %r12
    # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    testq   %rdx, %rdx
    jle     .Ldone

.Lkey_loop:
    # Load current key
    movq    (%rcx), %r10

    # Initialize lo = 0, hi = n
    xorl    %r11d, %r11d          # lo = 0
    movq    %rdi, %rax            # hi = n

.Lbsearch:
    cmpq    %r11, %rax
    jbe     .Lstore               # if lo >= hi, done

    # mid = (lo + hi) >> 1
    leaq    (%r11,%rax), %r9
    shrq    $1, %r9

    # Compare sorted[mid] < key
    movq    (%rsi,%r9,8), %r12
    cmpq    %r10, %r12
    jge     .Lgo_left             # if sorted[mid] >= key, go left

    # sorted[mid] < key: lo = mid + 1
    leaq    1(%r9), %r11
    jmp     .Lbsearch

.Lgo_left:
    movq    %r9, %rax
    jmp     .Lbsearch

.Lstore:
    # Store lo to *idx
    movq    %r11, (%r8)

    # Advance pointers and decrement count
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    popq    %r12
    ret
