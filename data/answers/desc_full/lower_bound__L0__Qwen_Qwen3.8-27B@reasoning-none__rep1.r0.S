    .globl lower_bound
    .text
    .p2align 4

lower_bound:
    # System V AMD64 calling convention:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    mov %rsp, %rbp
    and $-16, %rsp

    # Save arguments to callee-saved registers
    mov %rdi, %r12    # r12 = n
    mov %rsi, %r13    # r13 = sorted
    mov %rdx, %r14    # r14 = q
    mov %rcx, %r15    # r15 = keys
    mov %r8, %rbp     # rbp  = idx

    # t = 0
    xor %rcx, %rcx    # rcx = t

.outer_loop:
    cmp %r14, %rcx    # t < q?
    jge .done

    # Load keys[t]
    mov (%r15,%rcx,8), %r11

    # lo = 0, hi = n
    xor %rax, %rax    # rax = lo = 0
    mov %r12, %rbx    # rbx = hi = n

.inner_loop:
    cmp %rbx, %rax    # lo < hi?
    jge .store_idx

    # mid = lo + (hi - lo) / 2
    # Compute in r9
    mov %rbx, %r9
    sub %rax, %r9     # r9 = hi - lo
    shr %r9, 1        # r9 = (hi - lo) / 2
    add %rax, %r9     # r9 = lo + (hi - lo)/2 = mid

    # Load sorted[mid]
    lea (%r13,%r9,8), %r10
    mov (%r10), %r10  # r10 = sorted[mid]

    # if (sorted[mid] < keys[t])
    cmp %r11, %r10
    jge .go_hi

    # lo = mid + 1
    mov %r9, %rax
    inc %rax
    jmp .inner_loop

.go_hi:
    # hi = mid
    mov %r9, %rbx
    jmp .inner_loop

.store_idx:
    # idx[t] = lo
    mov %rax, %r9
    mov %rcx, %r10
    mov %r9, (%rbp,%r10,8)

    # t++
    inc %rcx
    jmp .outer_loop

.done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
