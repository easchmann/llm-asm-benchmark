        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
        # Store callee-saved registers used
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        push    %rbp

        movq    %rsi, %r14          // r14 -> sorted
        movq    %rcx, %r13          // r13 -> keys
        movq    %r8,  %r12          // r12 -> idx
        movq    %rdx, %r9           // r9  = q
        movq    %rdi, %r10          // r10 = n

.Lqloop:
        movq    (%r13), %r11        // r11 = key = keys[t]

        xorq    %r15, %r15          // r15 = lo = 0
        movq    %r10, %rbx          // rbx = hi = n

.Lscalar_loop:
        cmpq    %rbx, %r15
        jge     .Lscalar_done

        movq    %r15, %rax
        addq    %rbx, %rax
        shrq    $1, %rax            // rax = mid

        movq    (%r14, %rax, 8), %rdx # rdx = sorted[mid]

        cmpq    %r11, %rdx          # compare sorted[mid] with key
        jge     .Lhigh              # if sorted[mid] >= key -> hi = mid

        leaq    1(%rax), %r15       # lo = mid + 1
        jmp     .Lscalar_loop

.Lhigh:
        movq    %rax, %rbx          # hi = mid
        jmp     .Lscalar_loop

.Lscalar_done:
        movq    %r15, (%r12)        # idx[t] = lo

        addq    $8, %r13            # keys++
        addq    $8, %r12            # idx++
        decq    %r9
        jnz     .Lqloop

        pop     %rbp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
