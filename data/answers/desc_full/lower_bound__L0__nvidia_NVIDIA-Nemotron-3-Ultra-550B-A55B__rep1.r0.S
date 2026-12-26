.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    push %rbx                 # save callee-saved register

    mov %rcx, %rbx            # rbx = keys pointer
    mov %rdx, %r9             # r9  = q
    mov %r8,  %r10            # r10 = idx pointer
    xor %r8,  %r8             # r8  = t (loop index)

    test %r9, %r9
    jz .Lend

.Lloop_t:
    mov (%rbx,%r8,8), %r11    # r11 = keys[t]

    # Binary search for lower bound of r11 in sorted[0..n-1]
    xor %rax, %rax            # lo = 0
    mov %rdi, %rdx            # hi = n
    jmp .Lbs_cond

.Lbs_loop:
    mov %rdx, %rcx
    sub %rax, %rcx            # rcx = hi - lo
    shr %rcx                  # rcx = (hi - lo) / 2
    add %rax, %rcx            # rcx = mid = lo + (hi - lo)/2

    cmp (%rsi,%rcx,8), %r11   # compare sorted[mid] with key
    jge .Lhi_update

    # sorted[mid] < key  => lo = mid + 1
    lea 1(%rcx), %rax
    jmp .Lbs_cond

.Lhi_update:
    # sorted[mid] >= key => hi = mid
    mov %rcx, %rdx

.Lbs_cond:
    cmp %rax, %rdx
    jl .Lbs_loop

    # store result
    mov %rax, (%r10,%r8,8)    # idx[t] = lo

    inc %r8
    cmp %r8, %r9
    jl .Lloop_t

.Lend:
    pop %rbx
    ret

.size lower_bound, .-lower_bound
