.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rdi, %rbx        # n
    mov %rsi, %r13        # sorted
    mov %rdx, %r12        # q
    mov %rcx, %r14        # keys
    mov %r8,  %r15        # idx

    # Main loop over queries
    test %r12, %r12
    jz .Ldone

.Louter_loop:
    # Load current key
    mov (%r14), %r9       # key = keys[t]

    # Binary search: find smallest i in [0, n] with sorted[i] >= key
    xor %r10, %r10        # low = 0
    mov %rbx, %r11        # high = n

    # While low < high
    jmp .Lwhile_cond

.Lwhile_body:
    # mid = (low + high) >> 1
    mov %r10, %rax
    add %r11, %rax
    shr $1, %rax

    # Load sorted[mid]
    mov (%r13, %rax, 8), %rdi   # rdi = sorted[mid]

    # Compare sorted[mid] with key (signed comparison)
    cmp %rdi, %r9
    jl .Lless           # if sorted[mid] < key

    # else sorted[mid] >= key: high = mid
    mov %rax, %r11
    jmp .Lwhile_cond

.Lless:
    # low = mid + 1
    lea 1(%rax), %r10

.Lwhile_cond:
    cmp %r10, %r11
    jg .Lwhile_body

    # Store result low in idx[t]
    mov %r10, (%r15)

    # Advance to next query
    add $8, %r14
    add $8, %r15
    dec %r12
    jnz .Louter_loop

.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size lower_bound, .-lower_bound
