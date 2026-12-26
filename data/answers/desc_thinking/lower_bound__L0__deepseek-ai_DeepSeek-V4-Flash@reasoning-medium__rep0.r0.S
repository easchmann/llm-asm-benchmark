.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx      # rbx = n
    mov %rsi, %r12      # r12 = sorted
    mov %rdx, %r13      # r13 = q
    mov %rcx, %r14      # r14 = keys
    mov %r8,  %r15      # r15 = idx

    xor %rbp, %rbp      # t = 0

.Louter_loop:
    cmp %r13, %rbp      # t < q ?
    jge .Ldone

    mov (%r14,%rbp,8), %r11   # r11 = keys[t]

    # binary search: lo = 0, hi = n
    xor %rax, %rax            # lo = 0
    mov %rbx, %rdx            # hi = n

.Lbs_loop:
    cmp %rax, %rdx            # lo < hi ?
    jle .Lbs_end

    # mid = lo + (hi - lo) / 2   (kept in %rsi)
    mov %rdx, %rsi            # rsi = hi
    sub %rax, %rsi            # rsi = hi - lo
    shr $1, %rsi              # rsi = (hi - lo) / 2
    add %rax, %rsi            # rsi = mid

    mov (%r12,%rsi,8), %r10   # r10 = sorted[mid]

    cmp %r11, %r10            # sorted[mid] < keys[t] ?
    jge .Lbs_else

    # sorted[mid] < key → lo = mid + 1
    lea 1(%rsi), %rax
    jmp .Lbs_loop

.Lbs_else:
    # sorted[mid] >= key → hi = mid
    mov %rsi, %rdx
    jmp .Lbs_loop

.Lbs_end:
    # idx[t] = lo
    mov %rax, (%r15,%rbp,8)

    inc %rbp
    jmp .Louter_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
