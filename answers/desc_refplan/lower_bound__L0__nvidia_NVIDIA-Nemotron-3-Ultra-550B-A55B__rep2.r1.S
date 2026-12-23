.section .text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jz      .Lend

.Louter:
    movq    (%rcx), %r10        # load current key
    xorq    %r11, %r11          # lo = 0
    movq    %rdi, %rax          # hi = n

.Linner:
    cmpq    %r11, %rax
    jge     .Linner_done        # if lo >= hi, break
    movq    %rax, %r9
    subq    %r11, %r9
    shrq    %r9                 # (hi - lo) / 2
    addq    %r11, %r9           # mid = lo + (hi - lo)/2
    cmpq    (%rsi, %r9, 8), %r10 # compare sorted[mid] with key
    jg      .Lless              # if sorted[mid] < key (i.e., key > sorted[mid])
    movq    %r9, %rax           # hi = mid
    jmp     .Linner

.Lless:
    leaq    1(%r9), %r11        # lo = mid + 1
    jmp     .Linner

.Linner_done:
    movq    %r11, (%r8)         # store lo into idx
    addq    $8, %rcx            # advance keys pointer
    addq    $8, %r8             # advance idx pointer
    decq    %rdx
    jnz     .Louter

.Lend:
    ret

.size lower_bound, .-lower_bound
