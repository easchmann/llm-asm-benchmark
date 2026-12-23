    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    // Prologue not needed (leaf function, no callee-saved used)
    testq   %rdx, %rdx
    jle     .Ldone                  // if q <= 0, nothing to do

    // For each key, perform a binary search on sorted[0..n)
    // We'll iterate using r9 (key index).
    xorl    %r9d, %r9d              // t = 0

.Lloop_t:
    movq    (%rcx,%r9,8), %r10      // load keys[t]
    // Binary search bounds: lo = 0, hi = n
    xorl    %r11d, %r11d            // lo = 0
    movq    %rdi, %r12              // hi = n

.Lwhile:
    cmpq    %r12, %r11
    jge     .Lfound                 // if lo >= hi, done

    // mid = lo + (hi - lo) / 2
    movq    %r12, %r13
    subq    %r11, %r13              // hi - lo
    shrq    %r13                    // (hi-lo)/2
    addq    %r11, %r13              // mid

    movq    (%rsi,%r13,8), %r14     // sorted[mid]
    cmpq    %r14, %r10              // compare keys[t] with sorted[mid]
    jle     .Lset_hi                // if key <= sorted[mid] => hi = mid
    // else lo = mid + 1
    leaq    1(%r13), %r11
    jmp     .Lwhile

.Lset_hi:
    movq    %r13, %r12
    jmp     .Lwhile

.Lfound:
    movq    %r11, (%r8,%r9,8)       // idx[t] = lo
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lloop_t

.Ldone:
    ret
    .size lower_bound, .-lower_bound
