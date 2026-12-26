        .text
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        # Save callee-saved registers
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # Arguments:
        #   rdi = n
        #   rsi = sorted
        #   rdx = q
        #   rcx = keys
        #   r8  = idx

        movq    %rdi, %r9           # r9 = n
        xorq    %r10, %r10          # t = 0

.Lloop_t:
        cmpq    %rdx, %r10
        jge     .Ldone              # if t >= q, exit

        movq    (%rcx,%r10,8), %r11 # r11 = keys[t]

        # Binary search: low = r12, high = r13
        xorq    %r12, %r12          # low = 0
        movq    %r9, %r13           # high = n

.Lbsearch:
        cmpq    %r13, %r12
        jge     .Lbin_done          # low >= high, done

        movq    %r12, %r14
        addq    %r13, %r14          # low + high
        shrq    $1, %r14            # mid = (low + high) / 2

        movq    (%rsi,%r14,8), %r15 # r15 = sorted[mid]

        # if (sorted[mid] < key) low = mid + 1 else high = mid
        cmpq    %r11, %r15
        jl      .Lset_low
        movq    %r14, %r13          # high = mid
        jmp     .Lbsearch

.Lset_low:
        leaq    1(%r14), %r12       # low = mid + 1
        jmp     .Lbsearch

.Lbin_done:
        movq    %r12, (%r8,%r10,8)  # idx[t] = low

        incq    %r10
        jmp     .Lloop_t

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
