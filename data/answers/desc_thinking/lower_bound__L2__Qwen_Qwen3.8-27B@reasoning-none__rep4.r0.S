# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# Arguments (System V AMD64 ABI):
#   %rdi = n
#   %rsi = sorted
#   %rdx = q
#   %rcx = keys
#   %r8  = idx

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx

    pushq   %rbp
    movq    %rsp, %rbp

    # Check if q is zero (though problem says q >= 1, handle anyway)
    testq   %rdx, %rdx
    je      .Ldone

    testq   %rdi, %rdi
    jle     .Lall_zero

.Lloop_outer:
    # t = 0 initially, then incremented
    # We'll use a register for t
    # Let's set up: t is in %r11
    xorl    %r11d, %r11d    # t = 0

.Lloop_keys:
    # Load keys[t]
    movq    (%rcx, %r11, 8), %r9    # %r9 = keys[t]

    # Binary search for lower_bound of %r9 in sorted[0..n-1]
    # We need to find the smallest index i such that sorted[i] >= keys[t]
    # If all elements are < keys[t], then i = n
    #
    # Binary search: lo = 0, hi = n
    # while (lo < hi) {
    #     mid = (lo + hi) / 2;
    #     if (sorted[mid] < keys[t]) lo = mid + 1;
    #     else hi = mid;
    # }
    # result = lo

    xorl    %r10d, %r10d        # lo = 0
    movq    %rdi, %rax          # hi = n

.Lbinary_search:
    cmpl    %r10d, %rax         # if lo >= hi, done
    jge     .Lbs_done

    # mid = (lo + hi) / 2
    # Need to be careful about overflow, but n is long so (lo+hi) could overflow 32-bit
    # But lo and hi are both <= n which is a long. Let's use 64-bit.
    movq    %r10, %rbx          # %rbx = lo
    addq    %rax, %rbx          # %rbx = lo + hi
    shrq    %rbx, 1             # %rbx = mid

    # Compare sorted[mid] with keys[t]
    movq    (%rsi, %rbx, 8), %rcx    # %rcx = sorted[mid]
    cmpl    %r9d, %ecx        # if sorted[mid] < keys[t]
    jge     .Lbs_right        # if sorted[mid] >= keys[t], go right (hi = mid)
    # else (sorted[mid] < keys[t]): lo = mid + 1
    addl    $1, %r10d
    jmp     .Lbinary_search

.Lbs_right:
    movq    %rbx, %rax        # hi = mid

.Lbs_done:
    # result = lo = %r10
    movq    %r10, %rax        # %rax = the index

    # Store to idx[t]
    movq    %rax, (%r8, %r11, 8)

    # Next key
    addl    $1, %r11d
    cmpl    %rdx, %r11d
    jl      .Lloop_keys

.Ldone:
    popq    %rbp
    ret

# If n <= 0, all idx[t] = 0 (though problem says n >= 1)
.Lall_zero:
    xorl    %r11d, %r11d
    testq   %rdx, %rdx
    je      .Ldone2
.Lloop_zero:
    xorl    %r10d, %r10d
    movq    %r10, (%r8, %r11, 8)
    addl    $1, %r11d
    cmpl    %rdx, %r11d
    jl      .Lloop_zero
.Ldone2:
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
