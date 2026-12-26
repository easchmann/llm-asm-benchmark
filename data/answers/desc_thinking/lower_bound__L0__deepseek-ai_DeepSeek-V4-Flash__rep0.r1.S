    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp               # align stack

    mov %rdi, %r12             # r12 = n
    mov %rsi, %r13             # r13 = sorted
    mov %rdx, %r14             # r14 = q
    mov %rcx, %r15             # r15 = keys
    mov %r8, %rbx              # rbx = idx

    xor %eax, %eax             # t = 0

.Lt_loop:
    cmp %r14, %rax
    jge .Ldone

    mov (%r15,%rax,8), %r11    # r11 = keys[t]

    # binary search:
    xor %r8d, %r8d             # lo = 0
    mov %r12, %r9              # hi = n

.Lsearch:
    cmp %r9, %r8
    jge .Lstore

    mov %r9, %r10
    sub %r8, %r10              # r10 = hi - lo
    shr %r10                   # r10 = (hi-lo)/2
    add %r8, %r10              # r10 = mid

    mov (%r13,%r10,8), %rcx    # rcx = sorted[mid]
    cmp %r11, %rcx
    jge .Lge

    # sorted[mid] < key -> lo = mid+1
    lea 1(%r10), %r8
    jmp .Lsearch

.Lge:
    # hi = mid
    mov %r10, %r9
    jmp .Lsearch

.Lstore:
    mov %r8, (%rbx,%rax,8)     # idx[t] = lo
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
