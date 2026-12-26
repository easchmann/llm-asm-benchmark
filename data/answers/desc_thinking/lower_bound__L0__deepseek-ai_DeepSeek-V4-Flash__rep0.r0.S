    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Arguments:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # align stack

    # We'll keep:
    #   r12 = n (loop bound)
    #   r13 = sorted
    #   r14 = q
    #   r15 = keys
    #   rbx = idx
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx

    # for t = 0..q-1
    xor %eax, %eax          # t = 0
.Lt_loop:
    cmp %r14, %rax
    jge .Ldone

    # load keys[t] into r11
    mov (%r15,%rax,8), %r11

    # binary search:
    # lo = r8 (will use as temporary), hi = r9
    xor %r8d, %r8d          # lo = 0
    mov %r12, %r9           # hi = n

.Lsearch:
    cmp %r9, %r8
    jge .Lstore

    # mid = lo + (hi - lo)/2
    mov %r9, %r10
    sub %r8, %r10           # hi - lo
    shr %r10               # /2 (logical shift for unsigned; works for positive)
    add %r8, %r10           # mid

    mov (%r13,%r10,8), %r11 # tmp = sorted[mid]
    cmp %r11, %r11          # We must re-load sorted[mid], cmp with key
    # Actually let's redo cleanly:
    # Instead: load key again and compare properly
    # We'll keep key in r11, and load sorted[mid] into r10 (different register)
    mov %r10, %rdx          # save mid
    mov (%r13,%rdx,8), %rcx # sorted[mid]
    cmp %r11, %rcx
    jge .Lge

    # sorted[mid] < key => lo = mid+1
    lea 1(%rdx), %r8
    jmp .Lsearch

.Lge:
    # hi = mid
    mov %rdx, %r9
    jmp .Lsearch

.Lstore:
    mov %r8, (%rbx,%rax,8)  # idx[t] = lo
    inc %rax
    jmp .Lt_loop

.Ldone:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size lower_bound, .-lower_bound
