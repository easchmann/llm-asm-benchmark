.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments (System V AMD64 ABI):
    // rdi = n
    // rsi = sorted
    // rdx = q
    // rcx = keys
    // r8  = idx

    movq    %rdi, %r13        // r13 = n
    movq    %rsi, %r14        // r14 = sorted
    movq    %rcx, %r15        // r15 = keys
    movq    %r8,  %r12        // r12 = idx
    movq    %rdx, %rbx        // rbx = q (loop counter)

    .p2align 4
.Lkey_loop:
    // Load current key
    movq    (%r15), %rdx      // rdx = key
    addq    $8, %r15          // advance keys pointer

    // Branchless binary search for this key
    xorq    %r9, %r9          // lo = 0
    movq    %r13, %r10        // hi = n

    // n >= 1, so lo < hi initially -> enter loop directly
    jmp     .Lbs_cond

    .p2align 4
.Lbs_body:
    // mid = lo + (hi - lo) / 2
    movq    %r10, %r11
    subq    %r9, %r11         // r11 = hi - lo (>=0)
    shrq    %r11              // divide by 2 (unsigned, safe since hi>=lo)
    addq    %r9, %r11         // r11 = mid

    // Load sorted[mid]
    movq    (%r14,%r11,8), %rax   // rax = sorted[mid]

    // Compare key with sorted[mid] (key - sorted[mid])
    // We want: if (sorted[mid] < key) lo = mid+1; else hi = mid;
    // Equivalent to: if (key > sorted[mid]) lo = mid+1; else hi = mid;
    cmpq    %rax, %rdx            // key - sorted[mid]

    // mid + 1
    leaq    1(%r11), %r8

    // Conditional updates using flags from cmpq (key - sorted[mid]):
    // if (key > sorted[mid]) -> signed greater (ZF=0 && SF=OF) -> cmovg
    // else (key <= sorted[mid]) -> signed less or equal (ZF=1 || SF!=OF) -> cmovle
    cmovg   %r8, %r9          // if key > sorted[mid], lo = mid+1
    cmovle  %r11, %r10        // else hi = mid

.Lbs_cond:
    cmpq    %r9, %r10
    jl      .Lbs_body

    // Store result (lo is in r9)
    movq    %r9, (%r12)
    addq    $8, %r12          // advance idx pointer

    // Next key
    decq    %rbx
    jnz     .Lkey_loop

    // Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
