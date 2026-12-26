// lower_bound.S
// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    // Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    // Move arguments to safe registers (some might be clobbered by inner loops)
    mov %rdi, %r13          // n
    mov %rsi, %r14          // sorted
    mov %rdx, %r15          // q
    mov %rcx, %r12          // keys
    mov %r8, %rbx           // idx

    // For each query
    xor %ebp, %ebp          // t = 0
.Lquery_loop:
    cmp %r15, %rbp
    jge .Ldone

    // Load current key
    mov (%r12,%rbp,8), %rax    // key = keys[t]

    // Binary search: [low, high) = [0, n)
    xor %ecx, %ecx             // low = 0
    mov %r13, %rdx             // high = n

.Lbin_search:
    cmp %rdx, %rcx
    jae .Lfound               // low >= high -> found

    // mid = low + (high - low)/2
    mov %rdx, %rsi
    sub %rcx, %rsi            // high - low
    shr %rsi                  // (high-low)/2
    add %rcx, %rsi            // mid

    // compare sorted[mid] with key
    mov (%r14,%rsi,8), %rdi
    cmp %rax, %rdi
    jl .Lmove_right           // sorted[mid] < key -> go right
    // else go left
    mov %rsi, %rdx            // high = mid
    jmp .Lbin_search

.Lmove_right:
    lea 1(%rsi), %rcx         // low = mid+1
    jmp .Lbin_search

.Lfound:
    // idx[t] = low (in %rcx)
    mov %rcx, (%rbx,%rbp,8)
    
    // next query
    inc %rbp
    jmp .Lquery_loop

.Ldone:
    // restore callee-saved
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size lower_bound, .-lower_bound
