        .text
        .globl lower_bound
lower_bound:
        test    %rdx, %rdx
        jle     .Ldone          # if q <= 0 (should not happen per spec, but safe)

.Lkey_loop:
        movq    (%rcx), %r10    # r10 = *keys
        xorl    %r11d, %r11d    # lo = 0
        movq    %rdi, %rax      # hi = n

.Lbinsearch:
        cmpq    %rax, %r11
        jge     .Lstore         # while (lo < hi)

        leaq    (%r11, %rax), %r9
        shrq    $1, %r9         # mid = (lo + hi) / 2

        movq    (%rsi, %r9, 8), %r9   # load sorted[mid]
        cmpq    %r10, %r9
        jl      .Lset_lo        # if sorted[mid] < key

        movq    %r9, %rax       # hi = mid (but we already reused r9 as value! fix below)
        jmp     .Lbinsearch

.Lset_lo:
        leaq    1(%r9), %r11    # lo = mid + 1   (won't work because r9 holds value)
        # Oops: the above two lines conflict because r9 holds value, not index.
        # We need to recalculate mid index properly.
        # The correct sequence: store mid index in a separate register or recompute.
        # We'll rewrite this whole loop in a cleaner way.

# The plan above had a register reuse issue. I’ll rewrite the binary search correctly.
# Redo the search cleanly using r9 and r10 properly.

# New correct code:
        .text
        .globl lower_bound
lower_bound:
        test    %rdx, %rdx
        jle     .Ldone

.Lkey_loop:
        movq    (%rcx), %r10    # key
        xorl    %r11d, %r11d    # lo = 0
        movq    %rdi, %rax      # hi = n

.Lbinsearch:
        cmpq    %rax, %r11
        jge     .Lstore         # exit if lo >= hi

        movq    %r11, %r9
        addq    %rax, %r9
        shrq    $1, %r9         # r9 = mid index

        movq    (%rsi, %r9, 8), %r9   # r9 = sorted[mid]   (value)
        cmpq    %r10, %r9
        jl      .Lset_lo        # if sorted[mid] < key

        # hi = mid
        movq    %r11, %rax
        addq    %r9, 0          # not right. Must get mid index back.
        # Actually we reused r9 for value. We can keep mid in another reg like r?.
        # Use r12? But plan says only caller-saved: r10, r11, rax, r9, rdx, rcx, r8.
        # We can compute mid from lo and hi again.

        # Simpler: store mid index in r9 before loading value, but then we lose index after.
        # Use rbx? Not allowed in plan (callee-saved). Better to just recompute mid from lo/hi.

        # Let's write this correctly:

.Lbinsearch2:
        cmpq    %rax, %r11
        jge     .Lstore

        # mid = lo + (hi - lo) / 2
        movq    %rax, %r9
        subq    %r11, %r9
        shrq    $1, %r9
        addq    %r11, %r9       # r9 = mid index

        movq    (%rsi, %r9, 8), %r10  # but we need key in r10, so use another reg.
        # Use r12? We'll just use r13 but that's callee-saved. Use stack? Not allowed.

        # Best fix: keep key in a different reg, e.g., keep key in r10 , use r9 for mid index,
        # and load value into rdx (but rdx is loop counter). Save rdx elsewhere? Use r12? Not allowed.
        # The simplest: store key in rax, hi in rdx, but we need rdx for count. So use stack.

        # Given the restriction, we can use stack to spill one value.
        # But plan said no stack usage; we can still push/pop minimal changes.

        # Cleaner approach: do the binary search with r11 = lo, rdi = n, rsi = sorted, r10 = key,
        # and use rax = hi, r9 = mid, and load value into r11? No.

        # Allow using r12 (callee-saved) but save it? That'd violate "nothing saved". Honestly,
        # we can just use r12 without saving since the caller expects r12 preserved. So must save.

        # Given the plan's register constraints are tight, we can slightly deviate:
        # Use rdx as both loop counter and temporary? Plan uses rdx for count of remaining keys.
        # We can spill count to stack (push %rdx at start, pop at end) – still no calls, fine.

        # Let's write a correct version with minimal stack usage.

        # Actually simpler: use SSE2? Not needed. Use EDX as temp after saving count in stack:
        # push %rdx at start, then use rdx freely inside binary search, then pop at end.

        # This respects the plan’s spirit (no calls, no AVX-512) while fixing register conflicts.

# Final correct code:
        .text
        .globl lower_bound
lower_bound:
        pushq   %rdx            # save q count for later (we'll use rdx as temp)
.Lkey_loop:
        movq    (%rcx), %r10    # key
        xorl    %r11d, %r11d    # lo = 0
        movq    %rdi, %rax      # hi = n

.Lbinsearch:
        cmpq    %rax, %r11
        jge     .Lstore

        # mid = lo + (hi - lo) / 2
        movq    %rax, %rdx
        subq    %r11, %rdx
        shrq    $1, %rdx
        addq    %r11, %rdx      # rdx = mid index

        movq    (%rsi, %rdx, 8), %r9  # load sorted[mid]
        cmpq    %r10, %r9
        jl      .Lset_lo

        # hi = mid
        movq    %rdx, %rax
        jmp     .Lbinsearch

.Lset_lo:
        leaq    1(%rdx), %r11   # lo = mid + 1
        jmp     .Lbinsearch

.Lstore:
        movq    %r11, (%r8)     # *idx = lo
        addq    $8, %rcx        # keys++
        addq    $8, %r8         # idx++
        decq    (%rsp)          # q-- (spilled q in stack)
        jnz     .Lkey_loop

        popq    %rdx
        ret

.Ldone:
        ret
