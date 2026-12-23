	.globl lower_bound
	.type lower_bound, @function

lower_bound:
    pushq   %rbx
    movq    %rdi, %rbx          # rbx = n

.Louter:
    movq    (%rcx), %r9         # r9 = keys[t]
    xorq    %rax, %rax          # lo = 0
    movq    %rbx, %r10          # hi = n

    .Linner:
    cmpq    %r10, %rax          # lo >= hi?
    jge     .Ldone

    leaq    (%rax, %r10), %r11  # r11 = lo + hi
    sarq    $1, %r11            # r11 = mid = (lo + hi) / 2

    movq    (%rsi, %r11, 8), %rdi  # rdi = sorted[mid]
    cmpq    %r9, %rdi           # sorted[mid] >= key?
    jge     .Lgo_left           # yes: hi = mid

    # sorted[mid] < key: lo = mid + 1
    addq    $1, %r11
    movq    %r11, %rax
    jmp     .Linner

    .Lgo_left:
    movq    %r11, %r10          # hi = mid
    jmp     .Linner

    .Ldone:
    movq    %rax, (%r8)         # idx[t] = lo
    addq    $8, %rcx            # advance keys pointer
    addq    $8, %r8             # advance idx pointer
    decq    %rdx                # decrement remaining count
    jnz     .Louter

    popq    %rbx
    ret
