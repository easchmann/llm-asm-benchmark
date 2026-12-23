    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r9          // n
    mov %rsi, %r10         // sorted
    mov %rdx, %r11         // q
    mov %rcx, %r12         // keys
    mov %r8, %r13          // idx

    xor %r14, %r14         // t = 0
.Louter:
    cmp %r11, %r14
    jge .Ldone

    mov (%r12,%r14,8), %rbx   // key = keys[t]

    // Binary search: lo = 0, hi = n
    xor %r15, %r15         // lo = 0
    mov %r9, %rbp          // hi = n

.Lloop:
    cmp %r15, %rbp
    je .Lfound

    mov %rbp, %rax
    sub %r15, %rax
    shr %rax
    add %r15, %rax         // rax = mid

    cmp %rbx, (%r10,%rax,8)
    jge .Lgo_left          // if sorted[mid] >= key (signed), go left

    // else go right: lo = mid + 1
    lea 1(%rax), %r15
    jmp .Lloop

.Lgo_left:
    // hi = mid
    mov %rax, %rbp
    jmp .Lloop

.Lfound:
    mov %r15, (%r13,%r14,8)
    inc %r14
    jmp .Louter

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size lower_bound, .-lower_bound
