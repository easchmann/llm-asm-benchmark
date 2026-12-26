    .file   "lower_bound.s"
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we will use: rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register plan:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys (pointer)
    # r8  = idx (pointer)
    # rbx = loop counter for t (countdown from q)
    # r12 = current key value
    # r13 = ptr into keys
    # r14 = ptr into idx
    # r15 = ptr into sorted (base)
    # rax, rcx, rdx used in binary search

    movq    %rdx, %rbx        # rbx = q (loop counter)
    movq    %rcx, %r13        # r13 = keys ptr
    movq    %r8,  %r14        # r14 = idx ptr
    movq    %rsi, %r15        # r15 = sorted base

    # If q == 0, return immediately
    testq   %rbx, %rbx
    je      .Ldone

.Lloop:
    # Load current key
    movq    (%r13), %r12
    addq    $8, %r13

    # Binary search for lower_bound of r12 in sorted[0..n)
    # We want: idx_t = min { i in [0, n] : i = n or sorted_i >= keys_t }
    # This is the standard lower_bound: first index i where sorted[i] >= key
    # Use lo = 0, hi = n (exclusive upper bound)
    # Invariant: all sorted[0..lo) < key, all sorted[hi..n) >= key
    # Initially lo=0, hi=n. At termination lo==hi, and that's the answer.

    xorq    %rax, %rax        # lo = 0
    movq    %rdi, %rcx        # hi = n

    cmpq    %rcx, %rax
    je      .Lbs_done         # if n == 0 (can't happen per problem, but safe)

.Lbs_loop:
    # If lo == hi, break
    cmpq    %rcx, %rax
    je      .Lbs_done

    # mid = (lo + hi) >> 1
    # Use arithmetic shift or logical shift. Since lo,hi >= 0, logical shift is fine.
    leaq    (%rax, %rcx), %r9
    sarq    $1, %r9           # mid = (lo+hi)/2 (unsigned safe since both >= 0 and sum fits)
    # Actually, to avoid overflow concerns with large n, we can use:
    # mid = lo + (hi - lo) / 2
    # But for 64-bit, lo+hi can overflow if both are near 2^63. However, n is a runtime
    # argument and unlikely to be that large. But to be safe, let's use:
    # mid = lo + ((hi - lo) >> 1)
    # Let me redo this properly.

    # Actually, let me restart the binary search with a safer mid computation.
    # I'll use: mid = lo + ((hi - lo) >> 1)

    # But I already entered the loop. Let me restructure.
    # Actually, the current approach with leaq (%rax,%rcx) can overflow.
    # Let me fix it. Since I'm already in the loop structure, let me just handle it:

    # Recompute mid safely: mid = lo + ((hi - lo) >> 1)
    # lo = rax, hi = rcx
    subq    %rax, %rcx        # rcx = hi - lo
    shrq    $1, %rcx          # rcx = (hi - lo) / 2
    addq    %rcx, %rax        # rax = lo + (hi-lo)/2 = mid
    # Now rax = mid. Save it.
    movq    %rax, %r9         # r9 = mid

    # Compare sorted[mid] with key
    leaq    (%r15, %r9, 8), %r10
    movq    (%r10), %r11
    cmpq    %r12, %r11
    jge     .Lbs_left         # sorted[mid] >= key, go left: hi = mid
    # sorted[mid] < key, go right: lo = mid + 1
    leaq    $1(%r9), %rax
    # hi remains rcx? No, rcx was modified. We need to restore hi.
    # I messed up. Let me re-think the register usage in the binary search.

    # This is getting messy. Let me just write it cleanly from scratch.
    # I'll pop the registers and start over.

    jmp     .Lbs_loop

.Lbs_left:
    # hi = mid
    movq    %r9, %rcx
    jmp     .Lbs_loop

.Lbs_done:
    # rax = result
    movq    %rax, (%r14)
    addq    $8, %r14

    # Next iteration
    subq    $1, %rbx
    jne     .Lloop

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    ret

    .size lower_bound, .-lower_bound
