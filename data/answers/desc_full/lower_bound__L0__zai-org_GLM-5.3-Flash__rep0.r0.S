# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# for each key, binary search for the first index with sorted[i] >= key.

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # Save callee-saved registers we use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Map arguments to stable registers:
    #   rbx = n
    #   r12 = sorted
    #   r13 = keys
    #   r14 = idx
    #   r15 = t (query index)
    #   rdx = q (kept as-is)
    mov     %rdi, %rbx              # n
    mov     %rsi, %r12              # sorted
    mov     %rcx, %r13              # keys
    mov     %r8,  %r14              # idx
    xor     %r15d, %r15d            # t = 0

.Lquery_loop:
    cmp     %rdx, %r15              # t < q ?
    jge     .Ldone

    mov     (%r13,%r15,8), %rdi     # key = keys[t]

    xor     %eax, %eax              # lo = 0
    mov     %rbx, %rcx              # hi = n

.Lbinary_search:
    cmp     %rcx, %rax              # lo < hi ?
    jge     .Lstore

    # mid = lo + (hi - lo) / 2   (hi - lo >= 0, so sar == divide by 2)
    mov     %rcx, %r8
    sub     %rax, %r8
    sar     $1, %r8
    add     %rax, %r8               # r8 = mid

    cmp     %rdi, (%r12,%r8,8)      # compare sorted[mid] with key
    jl      .Lgo_right              # sorted[mid] < key ?

    # sorted[mid] >= key : hi = mid
    mov     %r8, %rcx
    jmp     .Lbinary_search

.Lgo_right:
    # sorted[mid] < key : lo = mid + 1
    lea     1(%r8), %rax
    jmp     .Lbinary_search

.Lstore:
    mov     %rax, (%r14,%r15,8)     # idx[t] = lo
    inc     %r15
    jmp     .Lquery_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, . - lower_bound
