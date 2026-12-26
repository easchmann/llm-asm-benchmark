.globl lower_bound

.text

lower_bound:
    # %rdi = n, %rsi = sorted, %rdx = q, %rcx = keys, %r8 = idx
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdx, %r12      # r12 = q
    mov  %rcx, %r13      # r13 = keys
    mov  %r8,  %r14      # r14 = idx
    mov  %rsi, %r15      # r15 = sorted
    mov  %rdi, %rbx      # rbx = n

    xor  %rax, %rax      # rax = t = 0

.outer_loop:
    cmp  %r12, %rax
    je   .done

    # Load the query key
    mov  (%r13, %rax, 8), %r10   # r10 = keys[t]

    # Binary search: find smallest i such that sorted[i] >= keys[t]
    xor  %rdx, %rdx              # lo = 0
    mov  %rbx, %rcx              # hi = n

.bsearch:
    cmp  %rdx, %rcx
    je   .bsearch_done

    # mid = lo + (hi - lo) / 2
    mov  %rcx, %r11
    sub  %rdx, %r11
    shr  %r11, 1
    add  %rdx, %r11              # r11 = mid

    # Compare sorted[mid] with key (signed)
    # cmp %r10, mem  => flags set by sorted[mid] - key
    cmp  %r10, (%r15, %r11, 8)
    jge  .hi_eq_mid

    # sorted[mid] < key  =>  lo = mid + 1
    add  $1, %rdx
    jmp  .bsearch

.hi_eq_mid:
    # sorted[mid] >= key  =>  hi = mid
    mov  %r11, %rcx
    jmp  .bsearch

.bsearch_done:
    # lo is the lower_bound index
    mov  %rdx, (%r14, %rax, 8)   # idx[t] = lo

    inc  %rax
    jmp  .outer_loop

.done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
