        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

        # Process each key
.Lkeys_loop:
        testq   %rdx, %rdx
        jz      .Ldone

        movq    (%rcx), %r10          # r10 = key
        xorl    %r11d, %r11d          # lo = 0
        movq    %rdi, %rax            # hi = n

.Lbs_loop:
        cmpq    %rax, %r11
        jae     .Lstore                # if lo >= hi, done

        leaq    (%r11, %rax), %r9
        shrq    $1, %r9                # mid = (lo + hi) / 2

        cmpq    %r10, (%rsi, %r9, 8)   # compare sorted[mid] with key
        jge     .Lset_hi               # if sorted[mid] >= key, hi = mid
        leaq    1(%r9), %r11           # else lo = mid + 1
        jmp     .Lbs_loop

.Lset_hi:
        movq    %r9, %rax              # hi = mid
        jmp     .Lbs_loop

.Lstore:
        movq    %r11, (%r8)            # *idx = lo
        addq    $8, %rcx               # keys++
        addq    $8, %r8                # idx++
        decq    %rdx
        jnz     .Lkeys_loop

.Ldone:
        ret
        .size   lower_bound, .-lower_bound
