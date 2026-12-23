    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbx

    mov     %rdi, %r12      # r12 = n
    mov     %rsi, %r13      # r13 = sorted
    mov     %rdx, %r14      # r14 = q
    mov     %rcx, %r15      # r15 = keys
    mov     %r8,  %rbx      # rbx = idx

    # Check if q == 0
    test    %r14, %r14
    jz      .done

    # Process each query
    xor     %r11, %r11      # r11 = t (query index)

.queries_loop:
    cmp     %r14, %r11
    jge     .done

    # Load keys[t]
    mov     (%r15,%r11,8), %r10    # r10 = keys[t]

    # Binary search for lower_bound in sorted[0..n-1]
    # We want the smallest i in 0..n such that i == n or sorted[i] >= keys[t]
    # low = 0, high = n
    # While low < high:
    #   mid = (low + high) / 2
    #   if sorted[mid] < keys[t], low = mid + 1
    #   else high = mid
    # idx[t] = low

    xor     %r9, %r9        # r9 = low = 0
    mov     %r12, %rax      # rax = high = n

.bsearch_loop:
    cmp     %rax, %r9
    jge     .bsearch_done   # if low >= high, done

    # mid = (low + high) / 2
    mov     %r9, %r8
    add     %rax, %r8
    shr     %r8, 1          # r8 = mid

    # Load sorted[mid] into rcx
    mov     (%r13,%r8,8), %rcx    # rcx = sorted[mid]

    # Compare with key (r10)
    cmp     %r10, %rcx
    jl      .go_low          # sorted[mid] < key, so low = mid + 1

    # sorted[mid] >= key, so high = mid
    mov     %r8, %rax
    jmp     .bsearch_loop

.go_low:
    # sorted[mid] < key: low = mid + 1
    lea     1(%r8), %r9
    jmp     .bsearch_loop

.bsearch_done:
    # r9 = low = answer
    mov     %r9, (%rbx,%r11,8)   # idx[t] = low

    inc     %r11
    jmp     .queries_loop

.done:
    pop     %rbx
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size lower_bound, .-lower_bound
