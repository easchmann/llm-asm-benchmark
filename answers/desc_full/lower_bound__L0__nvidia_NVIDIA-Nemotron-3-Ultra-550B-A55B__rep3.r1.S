.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # n
    mov %rsi, %r13        # sorted
    mov %rdx, %rbp        # q
    mov %rcx, %r14        # keys
    mov %r8,  %r15        # idx

    xor %rbx, %rbx        # t = 0
    test %rbp, %rbp
    jz .L_done

.L_loop_t:
    mov (%r14,%rbx,8), %rax       # key = keys[t]

    # binary search for this key
    xor %rdi, %rdi                # lo = 0
    mov %r12, %rsi                # hi = n
    jmp .L_check_loop

.L_search_loop:
    mov %rsi, %rdx
    sub %rdi, %rdx
    shr $1, %rdx                  # (hi - lo) / 2
    add %rdi, %rdx                # mid = lo + (hi - lo)/2

    mov (%r13,%rdx,8), %rcx       # sorted[mid]
    cmp %rax, %rcx                # compare key with sorted[mid]
    jl .L_less                    # if sorted[mid] < key

    mov %rdx, %rsi                # hi = mid
    jmp .L_check_loop

.L_less:
    lea 1(%rdx), %rdi             # lo = mid + 1

.L_check_loop:
    cmp %rdi, %rsi                # hi - lo
    jg .L_search_loop             # continue while lo < hi (signed: hi > lo)

    mov %rdi, (%r15,%rbx,8)       # idx[t] = lo

    inc %rbx
    cmp %rbp, %rbx
    jl .L_loop_t

.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
