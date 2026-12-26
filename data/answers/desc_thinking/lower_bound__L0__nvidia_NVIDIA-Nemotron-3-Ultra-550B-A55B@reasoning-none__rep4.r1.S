.global lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    test %rdx, %rdx
    je  .Lend

    # q >= 1 guaranteed, but be safe
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Save pointers that will be needed in inner loop
    mov %rsi, %r13        # sorted base
    mov %rcx, %r14        # keys base
    mov %r8,  %r15        # idx base
    mov %rdi, %r12        # n

    xor %rdi, %rdi        # t = 0

.Louter:
    mov (%r14,%rdi,8), %rbp   # p = keys[t]
    xor %rax, %rax            # lo = 0
    mov %r12, %rbx            # hi = n

.Linner:
    cmp %rax, %rbx
    jbe .Lfound               # if (lo >= hi) break

    mov %rbx, %rcx
    sub %rax, %rcx            # hi - lo
    shr %rcx                  # (hi - lo) / 2
    add %rax, %rcx            # mid = lo + (hi - lo)/2

    mov (%r13,%rcx,8), %rsi   # sorted[mid]
    cmp %rbp, %rsi            # sorted[mid] < p ?
    jl  .Lmove_lo
    # else hi = mid
    mov %rcx, %rbx
    jmp .Linner

.Lmove_lo:
    # lo = mid + 1
    lea 1(%rcx), %rax
    jmp .Linner

.Lfound:
    mov %rax, (%r15,%rdi,8)   # idx[t] = lo
    inc %rdi
    cmp %rdx, %rdi
    jne .Louter

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
.Lend:
    ret
.size lower_bound, .-lower_bound
