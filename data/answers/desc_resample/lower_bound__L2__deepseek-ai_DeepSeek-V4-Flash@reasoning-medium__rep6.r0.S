    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Move parameters to callee-saved registers
    mov %rdi, %r13         # n
    mov %rsi, %r14         # sorted
    mov %rdx, %r12         # q
    mov %rcx, %r15         # keys
    mov %r8,  %rbx         # idx

    xor %r10d, %r10d       # t = 0

.Louter_loop:
    cmp %r12, %r10
    jge .Ldone             # if t >= q, exit

    # key = keys[t]
    mov (%r15,%r10,8), %rdi

    # Binary search on sorted[0..n-1]
    xor %ecx, %ecx         # low = 0
    mov %r13, %rdx         # high = n
    jmp .Lcheck

.Lloop:
    # mid = low + (high - low) / 2
    mov %rdx, %rax
    sub %rcx, %rax
    shr %rax               # arithmetic shift right, works for non-negative
    add %rcx, %rax

    # compare sorted[mid] with key
    mov (%r14,%rax,8), %rsi
    cmp %rdi, %rsi
    jl .Lless              # if sorted[mid] < key
    mov %rax, %rdx         # high = mid
    jmp .Lcheck
.Lless:
    lea 1(%rax), %rcx      # low = mid + 1

.Lcheck:
    cmp %rcx, %rdx
    ja .Lloop              # while low < high (unsigned)

    # idx[t] = low
    mov %rcx, (%rbx,%r10,8)

    inc %r10               # t++
    jmp .Louter_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size lower_bound, .-lower_bound
