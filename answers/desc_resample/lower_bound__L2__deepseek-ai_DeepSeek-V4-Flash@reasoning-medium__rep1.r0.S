/* lower_bound: for each key, compute lower_bound index in sorted array.
   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
   System V AMD64, AT&T syntax. */

    .text
    .globl lower_bound
lower_bound:
    // Save callee-saved registers we will use
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    // t = 0 (use r9 as loop counter)
    xorl    %r9d, %r9d

.Lloop_t:
    cmp     %rdx, %r9
    jge     .Ldone

    // r12 = keys[t]
    mov     (%rcx,%r9,8), %r12

    // binary search: low = 0, high = n
    xor     %r13, %r13           // low = 0
    mov     %rdi, %r14           // high = n

.Lbinsearch:
    // while (low < high)
    cmp     %r13, %r14
    jle     .Lstore_result

    // mid = low + (high - low) / 2
    mov     %r14, %rax
    sub     %r13, %rax
    shr     %rax                 // (high - low) >> 1 (unsigned, safe for non‑negative)
    add     %r13, %rax           // rax = mid

    // compare sorted[mid] with key
    mov     (%rsi,%rax,8), %r15  // r15 = sorted[mid]
    cmp     %r12, %r15
    jl      .Lset_low            // if sorted[mid] < key -> low = mid + 1
    // else high = mid
    mov     %rax, %r14
    jmp     .Lbinsearch

.Lset_low:
    lea     1(%rax), %r13        // low = mid + 1
    jmp     .Lbinsearch

.Lstore_result:
    // idx[t] = low (r13)
    mov     %r13, (%r8,%r9,8)

    // t++
    inc     %r9
    jmp     .Lloop_t

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
