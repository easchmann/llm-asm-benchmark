        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
        testq   %rdx, %rdx
        je      .Ldone

.Lkeys_loop:
        movq    (%rcx), %r10          # key = *keys
        xorl    %r11d, %r11d          # lo = 0
        movq    %rdi, %rax            # hi = n

.Lbs_loop:
        cmpq    %rax, %r11
        jae     .Lstore                # lo >= hi -> done

        leaq    (%r11, %rax), %r9
        shrq    $1, %r9                # mid = (lo + hi) / 2

        cmpq    %r10, (%rsi, %r9, 8)   # sorted[mid] < key ?
        setl    %r9b
        movzbl  %r9b, %r9d
        negq    %r9
        andq    %r9, %r11              # if (sorted[mid] < key) lo = mid+1 else lo stays
        #  simpler version of conditional:
        #  if cmovl use: movq %r9, %r11; addq $1, %r11 if negative

        # Rewrite to plain branches for clarity/safety
        cmpq    %r10, (%rsi, %r9, 8)   # actually we must compute post compare
        jl      .Lless
        movq    %r9, %rax              # hi = mid
        jmp     .Lbs_loop
.Lless:
        leaq    1(%r9), %r11           # lo = mid + 1
        jmp     .Lbs_loop

.Lstore:
        movq    %r11, (%r8)            # *idx = lo
        addq    $8, %rcx               # keys++
        addq    $8, %r8                # idx++
        decq    %rdx
        jnz     .Lkeys_loop

.Ldone:
        ret
        .size lower_bound, .-lower_bound
