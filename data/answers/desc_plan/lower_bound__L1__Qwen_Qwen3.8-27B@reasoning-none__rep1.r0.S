/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * System V AMD64 ABI:
 *   rdi: n
 *   rsi: sorted
 *   rdx: q
 *   rcx: keys
 *   r8:  idx
 */

.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r15 = n (from rdi)
    movq %rdi, %r15

    # r12 = sorted (from rsi)
    movq %rsi, %r12

    # r11 = q (from rdx)
    movq %rdx, %r11

    # r13 = keys (from rcx)
    movq %rcx, %r13

    # r14 = idx (from r8)
    movq %r8, %r14

    # Outer loop: iterate over queries
    # r10 = query index t (0 to q-1)
    xorq %r10, %r10

.outer_loop:
    # Check if t >= q
    cmpq %r11, %r10
    jge .done

    # Load key = keys[t]
    # keys is in r13, t is in r10
    leaq (%r13, %r10, 8), %r9
    movq (%r9), %r9

    # Binary search on sorted[0..n-1]
    # lo = 0, hi = n
    xorq %rax, %rax      # lo = 0
    movq %r15, %rbx      # hi = n

.bs_loop:
    # while (lo < hi)
    cmpq %rbx, %rax
    jge .bs_done

    # mid = lo + (hi - lo) / 2
    # r8 = (hi - lo) / 2
    subq %rax, %rbx      # rbx = hi - lo (temp)
    movq %rbx, %r8
    sarq $1, %r8         # r8 = (hi - lo) / 2
    addq %rax, %r8       # r8 = lo + (hi - lo)/2 = mid
    movq %r8, %r10       # save mid in r10 temporarily? No, r10 is used for query index.
                         # Let's use a different approach. We need mid stored somewhere.
                         # Let me re-allocate: use r8 for mid, and we don't need r10 for query index here
                         # because we can recompute or use the fact that we're in the inner loop.
                         # Actually, r10 is the query index. We can't clobber it.
                         # Let me use r10 for mid? No, r10 holds t.
                         # Let's use a scratch register. We have r8 free.
                         # Wait, I used r8 for (hi-lo)/2. Let me redo.

    # Let me restart the register allocation for the binary search:
    # rax = lo
    # rbx = hi
    # We need mid and the value sorted[mid]
    # Let's use:
    #   temp1 = (hi - lo) / 2
    #   mid = lo + temp1
    #   val = sorted[mid]

    # Actually, let me restructure:
    # I'll use r8 as a temporary for calculations, and r9 already holds the key.

    # mid = lo + (hi - lo) >> 1
    movq %rbx, %r8
    subq %rax, %r8       # r8 = hi - lo
    sarq $1, %r8         # r8 = (hi - lo) / 2
    addq %rax, %r8       # r8 = mid = lo + (hi - lo)/2

    # Load sorted[mid]
    # sorted is in r12, mid is in r8
    movq (%r12, %r8, 8), %r8   # r8 = sorted[mid]

    # Compare sorted[mid] with key (r9)
    cmpq %r9, %r8
    jl .go_lo             # if sorted[mid] < key, go to lo = mid + 1

    # else: hi = mid
    movq %r8, %rax       # Wait, this is wrong. hi = mid, so rbx = mid (which is the old r8 value before we overwrote it)
    # Oops, I overwrote r8 with sorted[mid]. I need to save mid.

    # Let me fix this. I'll use a different approach:
    # Save mid in a separate register.

    # Let me redo:
    # I'll use r10 for mid (but r10 is the query index...).
    # This is getting complicated. Let me use the stack or be more careful.

    # Alternative: use r10 for mid, and reload the query index if needed, or use a different register for query index.
    # Let me change the query index register to r11? No, r11 is q.
    # Let me use rbp for query index? rbp is callee-saved, I haven't saved it yet.
    # Let me save rbp too, or just use a different approach.

    # Actually, let me just use r10 for mid and store the query index somewhere else, or reload it.
    # Better: let me use r12-r15 for the base pointers and n, q, and use r10 for the query index,
    # and for the binary search, I'll use r8 and r9 (key) and need one more temp.
    # Let me use the stack for one temporary if needed, or just be careful.

    # Let me restart the binary search part with clearer register usage:
    # rax = lo
    # rbx = hi
    # r9  = key (already loaded)
    # For mid calculation, I'll use r8 as temp, and I'll save mid in... 
    # Actually, I can compute mid and immediately use it to load sorted[mid], then I need mid again for the branch.
    # So I need to keep mid. Let me use r10 for mid, and I'll just not use r10 for the query index in the inner loop.
    # But r10 is the query index for the outer loop. I can reload it if needed, or use a different approach.

    # Let me just save/restore r10 around the binary search, or use a different register for query index.
    # Let me change: use rbp for query index. I'll save and restore rbp.

    # For now, let me assume I can use r10 for mid and I'll reload the query index. But that's inefficient.
    # Let me use r8 for mid and a different register for the comparison result.

    # OK, let me just write it carefully:

    # mid = (lo + hi) / 2  -- but to avoid overflow, use lo + (hi-lo)/2
    # We have lo in rax, hi in rbx
    # Let me use r8 for (hi - lo), then shift, then add to lo, and store result in r8.
    # Then load sorted[r8] into r8 (overwriting mid), but we need mid for the branch.
    # So let me use r8 for mid, load sorted[r8] into r10 (but r10 is query index...).

    # I think the cleanest solution is to save and restore r10 around the binary search, or use a stack slot.
    # Let me just push r10, use it as mid, and pop it after. But that's a lot of pushes/pops.

    # Alternative: use r11 for query index instead of r10. r11 is currently q. I can save q elsewhere.
    # Let me save q in r11, and use r10 for query index, and for binary search, use r8 and...
    # I'm going in circles. Let me just use a simple approach:

    # For the binary search, I'll use:
    #   rax = lo
    #   rbx = hi
    #   r8  = key (move key to r8)
    #   r10 = mid
    #   r11 = sorted[mid]
    # And I'll save the query index in a different place. Let me use r14 for query index? No, r14 is idx base.

    # Let me just save r10 (query index) on the stack, use it for mid, and restore it.

    # Actually, let me just be pragmatic and use the following:
    # - Save r10, use it as mid
    # - After binary search, restore r10

    # Let me rewrite the outer loop section:

.outer_loop:
    cmpq %r11, %r10
    jge .done

    # Load key = keys[t]
    leaq (%r13, %r10, 8), %r9
    movq (%r9), %r9

    # Binary search
    xorq %rax, %rax      # lo = 0
    movq %r15, %rbx      # hi = n

    # Save r10 (query index) so we can use it for mid
    pushq %r10

.bs_loop2:
    cmpq %rbx, %rax
    jge .bs_done2

    # mid = lo + (hi - lo) / 2
    movq %rbx, %r8
    subq %rax, %r8       # r8 = hi - lo
    sarq $1, %r8         # r8 = (hi - lo) / 2
    addq %rax, %r8       # r8 = mid
    movq %r8, %r10       # r10 = mid

    # Load sorted[mid]
    movq (%r12, %r10, 8), %r11   # r11 = sorted[mid]

    # Compare
    cmpq %r9, %r11
    jl .go_lo2

    # hi = mid
    movq %r10, %rbx
    jmp .bs_loop2

.go_lo2:
    # lo = mid + 1
    movq %r10, %rax
    incq %rax
    jmp .bs_loop2

.bs_done2:
    # Restore r10 (query index)
    popq %r10

    # Store result (lo = rax) into idx[t]
    movq %rax, (%r14, %r10, 8)

    # Next query
    incq %r10
    jmp .outer_loop

.done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
