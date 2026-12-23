        .text
        .globl lower_bound
lower_bound:
        movq    %rdx, %r14      # save q in r14 (callee-saved, but we'll preserve it)
        test    %r14, %r14
        jle     .Ldone          # if q <= 0 (not expected, but safe)

.Lkey_loop:
        movq    (%rcx), %r10    # r10 = key
        xorl    %r11d, %r11d    # lo = 0
        movq    %rdi, %rax      # hi = n

.Lbinsearch:
        cmpq    %rax, %r11
        jge     .Lstore         # exit while lo >= hi

        # mid = lo + (hi - lo) / 2
        movq    %rax, %r9
        subq    %r11, %r9
        shrq    $1, %r9
        addq    %r11, %r9       # r9 = mid index

        movq    (%rsi, %r9, 8), %rdx  # rdx = sorted[mid] - no conflict now
        cmpq    %r10, %rdx
        jl      .Lset_lo        # if sorted[mid] < key

        # hi = mid
        movq    %r9, %rax
        jmp     .Lbinsearch

.Lset_lo:
        leaq    1(%r9), %r11    # lo = mid + 1
        jmp     .Lbinsearch

.Lstore:
        movq    %r11, (%r8)     # *idx = lo
        addq    $8, %rcx        # keys++
        addq    $8, %r8         # idx++
        decq    %r14            # q-- (using r14)
        jnz     .Lkey_loop

.Ldone:
        ret
