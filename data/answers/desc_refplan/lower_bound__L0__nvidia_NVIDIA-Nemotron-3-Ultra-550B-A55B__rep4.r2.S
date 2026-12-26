.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Arguments per System V AMD64 ABI:
    #   %rdi = n
    #   %rsi = sorted
    #   %rdx = q
    #   %rcx = keys
    #   %r8  = idx

    movq    %rdi, %rax        # %rax = hi = n
    movq    %rdx, %rdi        # %rdi = q (remaining keys)

    testq   %rdi, %rdi
    jz      .Lreturn

.Louter_loop:
    movq    (%rcx), %r10      # %r10 = current key

    xorq    %r11, %r11        # %r11 = lo = 0
    # %rax already = hi = n

.Linner_loop:
    cmpq    %r11, %rax        # while (lo < hi)
    jge     .Lstore_result

    movq    %rax, %r9         # %r9 = hi
    subq    %r11, %r9         # %r9 = hi - lo
    sarq    $1, %r9           # %r9 = (hi - lo) / 2  (arithmetic shift)
    addq    %r11, %r9         # %r9 = mid = lo + (hi - lo)/2

    movq    (%rsi,%r9,8), %rdx   # %rdx = sorted[mid]  (temp)

    cmpq    %r10, %rdx        # if (sorted[mid] < key) signed
    jl      .Lmove_lo

    # hi = mid
    movq    %r9, %rax
    jmp     .Linner_loop

.Lmove_lo:
    # lo = mid + 1
    leaq    1(%r9), %r11
    jmp     .Linner_loop

.Lstore_result:
    movq    %r11, (%r8)       # idx[t] = lo

    addq    $8, %rcx          # advance keys pointer
    addq    $8, %r8           # advance idx pointer
    decq    %rdi              # decrement remaining keys
    jnz     .Louter_loop

.Lreturn:
    ret
.size lower_bound, .-lower_bound
