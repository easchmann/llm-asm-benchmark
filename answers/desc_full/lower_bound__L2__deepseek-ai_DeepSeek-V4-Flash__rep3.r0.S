    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    // Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    // r9 = n, r10 = q, r11 = keys, r12 = idx
    mov %rdi, %r9
    mov %rdx, %r10
    mov %rcx, %r11
    mov %r8, %r12

    // If q == 0, return immediately (though q >= 1 per spec)
    test %r10, %r10
    jz .Ldone

    // Outer loop over each key
    xor %r13, %r13          // t = 0 (key index)
.Louter:
    cmp %r10, %r13
    jge .Ldone

    // Load current key
    mov (%r11, %r13, 8), %rbx   // key = keys[t]

    // Binary search bounds: lo = 0, hi = n (exclusive)
    xor %r14, %r14          // lo = 0
    mov %r9, %r15           // hi = n

.Lloop:
    cmp %r14, %r15
    jle .Lfound             // if lo >= hi, done

    // mid = lo + (hi - lo) / 2
    mov %r14, %rax
    sub %r14, %r15
    shr %r15
    lea (%rax, %r15), %rbp  // rbp = mid
    add %rbp, %r15          // restore hi (hi = lo + (hi-lo) )  -- careful, we changed hi

    // Actually simpler: do the division first
    // Let's start over the loop for clarity but efficient
    jmp .Lloop_begin

.Lloop_begin:
    // lo = r14, hi = r15
    cmp %r14, %r15
    jle .Lfound

    // mid = lo + (hi - lo)/2
    mov %r15, %rax          // hi
    sub %r14, %rax          // hi - lo
    shr %rax                // (hi-lo)/2
    add %r14, %rax          // mid = lo + ...
    mov %rax, %rbp          // rbp = mid

    // Compare sorted[mid] with key
    mov (%rsi, %rbp, 8), %rcx
    cmp %rbx, %rcx
    jge .Lgo_left           // if sorted[mid] >= key, search left part

    // else go right: lo = mid + 1
    lea 1(%rbp), %r14
    jmp .Lloop_begin

.Lgo_left:
    // hi = mid
    mov %rbp, %r15
    jmp .Lloop_begin

.Lfound:
    // result index = lo (r14)
    mov %r14, (%r12, %r13, 8)   // idx[t] = lo
    inc %r13                    // t++
    jmp .Louter

.Ldone:
    // restore callee-saved regs
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size lower_bound, .-lower_bound
