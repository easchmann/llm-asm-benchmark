.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Arguments (System V x86-64):
    # %rdi: n
    # %rsi: sorted
    # %rdx: q
    # %rcx: keys
    # %r8:  idx

    # Save callee-saved registers
    push %rbx
    push %rcx
    push %rsi
    push %rdi
    push %r12
    push %r13
    push %r14
    push %r15

    # Load arguments into dedicated registers
    mov %rdi, %r10      # n
    mov %rsi, %r13      # sorted base
    mov %rdx, %r11      # q
    mov %rcx, %r14      # keys pointer
    mov %r8, %r15       # idx pointer

    mov $0, %rax        # t = 0

    # Outer loop: iterate over each key
    .Louter_loop:
        cmp %rax, %r11
        jge .Louter_done

        # Load current key
        mov (%r14), %r12    # key = keys[t]

        # Initialize binary search
        # Use %rbx for low, %r11 is q, so use a different register for high
        # Let's use %rbx for low, %r11 is taken by q. Use %r9 for high.
        # %r9 is caller-saved, so it's safe to use.
        mov $0, %rbx        # low = 0
        mov %r10, %r9       # high = n

        # Binary search loop
        .Lbinary_search:
            cmp %rbx, %r9
            jge .Lbinary_done

            # mid = (low + high) / 2
            lea (%rbx, %r9), %rcx
            sar $1, %rcx

            # Load sorted[mid]
            mov (%r13, %rcx, 8), %rdi

            # Compare sorted[mid] with key
            # If sorted[mid] >= key, high = mid
            # Else, low = mid + 1
            cmp %r12, %rdi
            jge .Lgo_right

            # sorted[mid] < key: low = mid + 1
            add $1, %rcx
            mov %rcx, %rbx
            jmp .Lbinary_search

        .Lgo_right:
            # sorted[mid] >= key: high = mid
            mov %rcx, %r9
            jmp .Lbinary_search

        .Lbinary_done:
            # Store result: idx[t] = low
            mov %rbx, (%r15)

        # Update pointers and counter
        add $8, %r14        # keys++
        add $8, %r15        # idx++
        inc %rax            # t++
        jmp .Louter_loop

    .Louter_done:
        # Restore callee-saved registers
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rdi
        pop %rsi
        pop %rcx
        pop %rbx

        ret

.size lower_bound, .-lower_bound
