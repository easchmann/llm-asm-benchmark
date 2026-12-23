/*
 * lower_bound: For each key in keys[0..q-1], find the smallest index i in [0, n]
 * such that i == n or sorted[i] >= keys[t]. Store in idx[t].
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * Arguments (System V AMD64):
 *   %rdi = n
 *   %rsi = sorted
 *   %rdx = q
 *   %rcx = keys
 *   %r8  = idx
 *
 * Callee-saved registers used: rbx, r12, r13, r14, r15
 * - r12: sorted base
 * - r13: keys base (current pointer in main loop)
 * - r14: idx base
 * - r15: n
 * - rbx: t (outer loop counter, 0..q-1)
 */

    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %r15        # n
    movq    %rsi, %r12        # sorted
    movq    %rdx, %rax        # q (use rax temporarily, will set up loop)
    movq    %rcx, %r13        # keys (current pointer)
    movq    %r8,  %r14        # idx (current pointer)

    # rax = q, rbx = 0 (t)
    xorl    %ebx, %ebx        # t = 0

    # Main outer loop: while (t < q)
    .Louter_cmp:
    cmpl    %ebx, %eax
    jge     .Ldone_outer

    # At this point: rbx = t, r13 = &keys[t], r14 = &idx[t]

    # Scalar binary search for keys[t]
    # Load the key
    movq    (%r13), %r11      # r11 = keys[t]

    # lo = 0, hi = n
    xorl    %eax, %eax        # lo = 0 (eax/rax)
    movq    %r15, %rcx        # hi = n (rcx/rax)

    .Lsearch_loop:
    # while (lo < hi)
    cmpq    %rcx, %rax
    jge     .Lsearch_done

    # mid = lo + (hi - lo) / 2
    # rdx = hi - lo
    subq    %rax, %rdx        # rdx = hi - lo
    shrq    $1, %rdx          # rdx = (hi - lo) / 2
    addq    %rax, %rdx        # rdx = lo + (hi - lo)/2 = mid

    # val = sorted[mid]
    leaq    (%r12, %rdx, 8), %r10
    movq    (%r10), %r10      # r10 = sorted[mid]

    # if (val >= key) hi = mid; else lo = mid + 1;
    cmpq    %r11, %r10
    jge     .Lgo_hi

    .Lgo_lo:
    addq    $1, %rdx          # lo = mid + 1
    movq    %rdx, %rax
    jmp     .Lsearch_loop

    .Lgo_hi:
    movq    %rdx, %rcx        # hi = mid
    jmp     .Lsearch_loop

    .Lsearch_done:
    # lo is in rax, store to idx[t]
    movq    %rax, (%r14)

    # Advance pointers and counter
    addq    $8, %r13          # keys++
    addq    $8, %r14          # idx++
    incl    %ebx              # t++

    jmp     .Louter_cmp

    .Ldone_outer:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
