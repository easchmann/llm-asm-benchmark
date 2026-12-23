.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    # Save callee-saved registers we will use
    push    %r12
    push    %r13

    # Arguments:
    #   %rdi = n (size of sorted)
    #   %rsi = sorted (const long*)
    #   %rdx = q (number of keys)
    #   %rcx = keys (const long*)
    #   %r8  = idx (long* output)

    xor     %r9, %r9            # i = 0
    test    %rdx, %rdx
    jle     .Lend               # q <= 0 (should not happen per spec)

.Louter_loop:
    cmp     %r9, %rdx
    jge     .Lend               # if i >= q, done

    # Load current key into %r12
    mov     (%rcx,%r9,8), %r12

    # Binary search on sorted[0..n-1]
    xor     %r10, %r10          # lo = 0
    mov     %rdi, %r11          # hi = n

.Lbinary_loop:
    cmp     %r10, %r11
    jge     .Lbinary_done       # if lo >= hi, break

    # mid = (lo + hi) >> 1
    mov     %r10, %rax
    add     %r11, %rax
    shr     %rax                # %rax = mid

    # Load sorted[mid] into %r13
    mov     (%rsi,%rax,8), %r13

    # Compare sorted[mid] with key (signed)
    cmp     %r12, %r13
    jl      .Lless              # if sorted[mid] < key

    # sorted[mid] >= key -> hi = mid
    mov     %rax, %r11
    jmp     .Lbinary_loop

.Lless:
    # sorted[mid] < key -> lo = mid + 1
    lea     1(%rax), %r10
    jmp     .Lbinary_loop

.Lbinary_done:
    # Store result (lo) into idx[i]
    mov     %r10, (%r8,%r9,8)

    inc     %r9
    jmp     .Louter_loop

.Lend:
    pop     %r13
    pop     %r12
    ret

.size lower_bound, .-lower_bound
