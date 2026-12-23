    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    // Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdx, %rdx
    jle     .Ldone                  // if q <= 0, nothing to do

    // Register usage:
    // rdi = n (preserved), rsi = sorted (preserved), rdx = q (preserved)
    // rcx = keys (preserved), r8 = idx (preserved)
    // r9 = t (loop index)
    // r10 = keys[t]
    // r11 = lo
    // r12 = hi
    // r13 = mid
    // r14 = sorted[mid]
    // r15 = temp for hi-lo

    xorl    %r9d, %r9d              // t = 0

.Lloop_t:
    movq    (%rcx,%r9,8), %r10      // load keys[t]
    xorl    %r11d, %r11d            // lo = 0
    movq    %rdi, %r12              // hi = n

.Lwhile:
    cmpq    %r12, %r11
    jge     .Lfound                 // if lo >= hi, done

    movq    %r12, %r13
    subq    %r11, %r13              // hi - lo
    movq    %r13, %r15
    shrq    %r13                    // (hi-lo)/2
    addq    %r11, %r13              // mid = lo + (hi-lo)/2

    movq    (%rsi,%r13,8), %r14     // sorted[mid]
    cmpq    %r14, %r10              // compare keys[t] with sorted[mid]
    jle     .Lset_hi                // if key <= sorted[mid] => hi = mid
    leaq    1(%r13), %r11           // else lo = mid + 1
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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
