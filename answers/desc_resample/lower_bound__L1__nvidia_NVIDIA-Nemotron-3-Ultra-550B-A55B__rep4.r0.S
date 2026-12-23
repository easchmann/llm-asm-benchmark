.section .text
.global lower_bound
.type lower_bound, @function
.align 16
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %rbx                # save callee-saved registers
    pushq   %r12
    movq    %rdx, %rbx          # rbx = q (loop counter)
    movq    %r8, %r12           # r12 = idx pointer (output array)
    # rcx = keys pointer, rdi = n, rsi = sorted (read-only)

    testq   %rbx, %rbx          # q >= 1 by specification, but guard anyway
    jz      .Ldone

.Louter:
    movq    (%rcx), %r9         # load current key
    addq    $8, %rcx            # advance keys pointer
    xorq    %r10, %r10          # low = 0
    movq    %rdi, %r11          # high = n

.Linner:
    cmpq    %r10, %r11          # while (low < high)
    jle     .Linner_end
    movq    %r11, %rax          # rax = high
    subq    %r10, %rax          # rax = high - low
    shrq    %rax                # rax = (high - low) / 2
    addq    %r10, %rax          # rax = mid = low + (high - low)/2
    movq    (%rsi,%rax,8), %rdx # rdx = sorted[mid]
    leaq    1(%rax), %r8        # r8 = mid + 1 (temporary, r8 saved in r12)
    cmpq    %r9, %rdx           # compare sorted[mid] with key
    cmovl   %r8, %r10           # if sorted[mid] < key: low = mid + 1
    cmovge  %rax, %r11          # else: high = mid
    jmp     .Linner

.Linner_end:
    movq    %r10, (%r12)        # store result (low == high == lower_bound)
    addq    $8, %r12            # advance idx pointer
    decq    %rbx
    jnz     .Louter

.Ldone:
    popq    %r12
    popq    %rbx
    ret
.size lower_bound, .-lower_bound
