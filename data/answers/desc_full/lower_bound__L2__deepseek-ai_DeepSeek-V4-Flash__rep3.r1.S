    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
// For each key, find the first index i in [0,n] such that sorted[i] >= key
// (or i = n if no such element), and store in idx[t].

lower_bound:
    // Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    // Keep parameters in non-volatile registers
    mov %rdi, %r9          // n
    mov %rsi, %r10         // sorted
    mov %rdx, %r11         // q
    mov %rcx, %r12         // keys
    mov %r8, %r13          // idx

    // Outer loop for each key
    xor %r14, %r14         // t = 0
.Louter:
    cmp %r11, %r14
    jge .Ldone

    // Load current key
    mov (%r12,%r14,8), %rbx   // key = keys[t]

    // Binary search on sorted[0..n-1] for lower bound
    // lo = 0, hi = n
    xor %r15, %r15         // lo = 0
    mov %r9, %rbp          // hi = n

.Lloop:
    cmp %r15, %rbp
    je .Lfound             // if lo == hi, done

    // mid = lo + (hi - lo) / 2
    mov %rbp, %rax
    sub %r15, %rax
    shr %rax
    add %r15, %rax         // rax = mid

    // Compare sorted[mid] with key
    cmp %rbx, (%r10,%rax,8)
    jae .Lgo_left          // if sorted[mid] >= key, go left

    // else go right: lo = mid + 1
    lea 1(%rax), %r15
    jmp .Lloop

.Lgo_left:
    // hi = mid
    mov %rax, %rbp
    jmp .Lloop

.Lfound:
    // Store result: idx[t] = lo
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
