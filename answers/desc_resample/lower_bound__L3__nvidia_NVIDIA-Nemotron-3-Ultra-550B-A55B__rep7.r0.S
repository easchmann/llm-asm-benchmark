.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12

    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdx, %r9           # r9 = q (loop counter)
    testq   %r9, %r9
    jz      .Ldone              # q >= 1 per spec, but safe

.Louter_loop:
    movq    (%rcx), %r10        # load key
    addq    $8, %rcx            # advance keys pointer

    xorq    %rbx, %rbx          # low = 0
    movq    %rdi, %rax          # high = n

.Lbin_loop:
    cmpq    %rax, %rbx
    jge     .Lbin_done

    leaq    (%rbx,%rax), %r11   # r11 = low + high
    shrq    $1, %r11            # mid = (low+high)/2
    movq    (%rsi,%r11,8), %r12 # r12 = sorted[mid]
    cmpq    %r10, %r12
    cmovge  %r11, %rax          # if sorted[mid] >= key: high = mid
    leaq    1(%r11), %r11       # r11 = mid + 1
    cmovl   %r11, %rbx          # if sorted[mid] < key: low = mid+1
    jmp     .Lbin_loop

.Lbin_done:
    movq    %rbx, (%r8)         # store result
    addq    $8, %r8             # advance idx pointer

    decq    %r9
    jnz     .Louter_loop

.Ldone:
    popq    %r12
    popq    %rbx
    ret
