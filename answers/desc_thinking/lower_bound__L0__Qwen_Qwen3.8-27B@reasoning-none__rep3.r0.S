    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n
    #   %rsi = sorted
    #   %rdx = q
    #   %rcx = keys
    #   %r8  = idx
    #
    # We'll use the following registers:
    #   %rdi = n (loop invariant during inner binary search)
    #   %rsi = sorted (loop invariant)
    #   %rdx = q (outer loop counter, we'll decrement)
    #   %rcx = keys
    #   %r8  = idx
    #
    # Let's set up:
    #   Outer loop: t from 0 to q-1
    #   We'll use %rax as t, or just iterate with %rdx counting down.
    #   Actually, let me use:
    #   %r12 = q (to preserve the count)
    #   %r13 = keys
    #   %r14 = idx
    #   %r15 = sorted
    #   %rbx = n

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r15      # r15 = sorted
    movq    %rcx, %r13      # r13 = keys
    movq    %r8,  %r14      # r14 = idx

    # Outer loop: for t = 0; t < q; t++
    # We'll use %rdx as the remaining count, and increment pointers.
    # Actually, let's use a counter.

    xorq    %rax, %rax      # rax = t = 0

.outer_loop:
    cmpq    %rax, %rdx
    jge     .done            # if t >= q, done

    # For each t, do binary search
    # lo = 0, hi = n
    xorq    %rcx, %rcx      # rcx = lo = 0
    movq    %rbx, %r8       # r8 = hi = n

    # Binary search loop:
    # while (lo < hi) {
    .bsearch_loop:
    cmpq    %rcx, %r8
    jge     .bsearch_done    # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    subq    %rcx, %r8       # r8 = hi - lo  (but we need to preserve lo)
    # Wait, we need to be careful. Let me redo:
    # We have lo in %rcx, hi in %r8.
    # mid = lo + (hi - lo) / 2

    # Let me use temporary registers more carefully.
    # Actually let me restart with clearer register allocation.

    # Let me restructure: I'll use specific registers for the binary search
    # and save/restore as needed. Since we're in a nested loop, let me be explicit.

    # Reload: lo in %rcx, hi in %r8 (from above)
    # Compute mid = lo + (hi - lo) / 2
    # Use %rdx temporarily? No, %rdx holds q. Let me use %r10, %r11.

    # Actually, I realize I need to be more careful. Let me rewrite the whole thing.

    # Let me start over with a cleaner approach.

    # I'll just redo the inner binary search properly.
    # Current state: %rcx = lo, %r8 = hi
    # We need to compute mid without destroying lo and hi.

    movq    %rcx, %r10      # r10 = lo
    movq    %r8,  %r11      # r11 = hi
    subq    %r10, %r11      # r11 = hi - lo
    shrq    $1, %r11        # r11 = (hi - lo) / 2
    addq    %r10, %r11      # r11 = lo + (hi - lo)/2 = mid

    # Now fetch sorted[mid] and compare with keys[t]
    # sorted is in %r15, mid in %r11
    # keys is in %r13, t in %rax
    movq    (%r15,%r11,8), %r10   # r10 = sorted[mid]
    movq    (%r13,%rax,8), %r12   # r12 = keys[t]

    cmpq    %r12, %r10      # compare sorted[mid] with keys[t]
    jl      .go_lo          # if sorted[mid] < keys[t], lo = mid + 1
    .go_hi:
    movq    %r11, %r8       # hi = mid
    jmp     .bsearch_loop
    .go_lo:
    addq    $1, %r11        # r11 = mid + 1
    movq    %r11, %rcx      # lo = mid + 1
    jmp     .bsearch_loop

    .bsearch_done:
    # lo is in %rcx
    # idx[t] = lo
    movq    %rcx, (%r14,%rax,8)

    incq    %rax
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
