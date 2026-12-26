.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdx, %r9            # r9 = q (counter)
    movq    %rcx, %r10           # r10 = keys pointer
    movq    %r8,  %r11           # r11 = idx pointer
    testq   %r9, %r9
    jz      .Lreturn             # q >= 1 per spec, but safe guard

.Louter:
    movq    (%r10), %rax         # load current key
    xorq    %rcx, %rcx           # low = 0
    movq    %rdi, %rdx           # high = n

.Linner:
    cmpq    %rdx, %rcx           # compare high, low (low - high)
    jge     .Lfound              # if low >= high, done

    # mid = low + (high - low) / 2
    movq    %rdx, %r8            # r8 = high
    subq    %rcx, %r8            # r8 = high - low
    shrq    $1, %r8              # r8 = (high - low) / 2
    addq    %rcx, %r8            # r8 = mid

    # Compare sorted[mid] with key (rax)
    cmpq    %rax, (%rsi, %r8, 8) # sorted[mid] - key
    jl      .Lless               # if sorted[mid] < key (signed)

    # sorted[mid] >= key
    movq    %r8, %rdx            # high = mid
    jmp     .Linner

.Lless:
    # sorted[mid] < key
    leaq    1(%r8), %rcx         # low = mid + 1
    jmp     .Linner

.Lfound:
    movq    %rcx, (%r11)         # store result (low)
    addq    $8, %r10             # advance keys pointer
    addq    $8, %r11             # advance idx pointer
    decq    %r9
    jnz     .Louter

.Lreturn:
    ret

.size lower_bound, .-lower_bound

.section .note.GNU-stack,"",@progbits
