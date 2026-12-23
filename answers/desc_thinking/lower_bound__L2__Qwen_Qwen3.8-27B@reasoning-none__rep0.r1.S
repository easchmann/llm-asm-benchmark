    .globl lower_bound
    .text
    .type lower_bound, @function

lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # System V x86-64 calling convention:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    # Save arguments
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = sorted
    movq    %rdx, %r14      # r14 = q
    movq    %rcx, %r15      # r15 = keys
    movq    %r8,  %rbx      # rbx  = idx

    # Loop over each key
    movq    $0, %r11        # t = 0

    .Lkey_loop:
    cmpq    %r14, %r11
    jge     .Ldone          # if t >= q, done

    # Load key
    movq    (%r15, %r11, 8), %r10   # r10 = keys[t]

    # Binary search: find smallest i in [0, n] such that sorted[i] >= r10
    # low = 0, high = n
    movq    $0, %r9         # r9 = low
    movq    %r12, %rax      # rax = high

    .Lbin_search:
    cmpq    %rax, %r9       # compare low (r9) with high (rax)
    jge     .Lbin_search_done

    # mid = (low + high) / 2
    # To avoid overflow, use: low + (high - low) / 2
    # r10 is used for key, so we need another register
    # Use rcx for (high - low)
    movq    %rax, %rcx      # rcx = high
    subq    %r9, %rcx       # rcx = high - low
    sarq    $1, %rcx        # rcx = (high - low) / 2
    addq    %r9, %rcx       # rcx = low + (high - low) / 2 = mid

    # Check sorted[mid] >= key (r10)
    movq    (%r13, %rcx, 8), %rax   # rax = sorted[mid]
    cmpq    %r10, %rax              # compare sorted[mid] with key
    jge     .Lbin_search_ge

    # sorted[mid] < key: low = mid + 1
    leaq    1(%rcx), %r9
    jmp     .Lbin_search

    .Lbin_search_ge:
    # sorted[mid] >= key: high = mid
    movq    %rcx, %rax
    jmp     .Lbin_search

    .Lbin_search_done:
    # r9 = the lower bound index
    movq    %r9, (%rbx, %r11, 8)  # idx[t] = r9

    incq    %r11
    jmp     .Lkey_loop

    .Ldone:
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
