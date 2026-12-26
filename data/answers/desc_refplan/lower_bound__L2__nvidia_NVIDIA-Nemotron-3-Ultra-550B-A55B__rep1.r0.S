.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # All registers used are caller-saved per System V AMD64 ABI.
    # Outer loop over q keys.
    testq   %rdx, %rdx
    jz      .Lreturn          # q >= 1 per spec, but safe guard

.Louter:
    movq    (%rcx), %r10      # Load current key into r10
    xorq    %r11, %r11        # lo = 0
    movq    %rdi, %rax        # hi = n
    jmp     .Linner_check     # Enter binary search with condition check

.Linner:
    movq    %r11, %r9         # mid = lo
    addq    %rax, %r9         # mid += hi
    shrq    $1, %r9           # mid = (lo + hi) >> 1 (logical shift, indices are non-negative)

    # Compare sorted[mid] with key (signed comparison)
    # cmpq src, dst -> dst - src. We want sorted[mid] - key.
    cmpq    %r10, (%rsi, %r9, 8)
    jl      .Lless            # If sorted[mid] < key (signed), go to .Lless

    # sorted[mid] >= key: hi = mid
    movq    %r9, %rax
    jmp     .Linner_check

.Lless:
    # sorted[mid] < key: lo = mid + 1
    leaq    1(%r9), %r11

.Linner_check:
    # Loop while lo < hi (signed comparison works since both are >= 0)
    cmpq    %rax, %r11
    jl      .Linner

    # Store result (lo) to idx
    movq    %r11, (%r8)

    # Advance to next key
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Louter

.Lreturn:
    ret
