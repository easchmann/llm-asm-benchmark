.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = sorted
    mov %rdx, %rax        # rax = q (outer loop counter)
    mov %rcx, %r14        # r14 = keys
    mov %r8,  %r15        # r15 = idx

    test %rax, %rax
    je   .Ldone

.Louter:
    mov %r12, %rcx        # hi = n  (rcx = hi)
    xor %rbx, %rbx        # lo = 0  (rbx = lo)
    mov (%r14), %rdx      # rdx = keys[t]

.Lbs:
    cmp %rcx, %rbx        # lo - hi
    jge .Lbs_done         # if lo >= hi, done
    mov %rcx, %rsi        # rsi = hi
    sub %rbx, %rsi        # rsi = hi - lo
    shr $1, %rsi          # rsi = (hi - lo) / 2
    add %rbx, %rsi        # rsi = mid = lo + (hi - lo)/2
    mov (%r13, %rsi, 8), %r8   # r8 = sorted[mid]
    cmp %rdx, %r8         # sorted[mid] - keys[t]
    jge .Lbs_hi
    # sorted[mid] < keys[t] => lo = mid + 1
    lea 1(%rsi), %rbx
    jmp .Lbs

.Lbs_hi:
    # sorted[mid] >= keys[t] => hi = mid
    mov %rsi, %rcx
    jmp .Lbs

.Lbs_done:
    mov %rbx, (%r15)      # idx[t] = lo
    add $8, %r14          # keys += sizeof(long)
    add $8, %r15          # idx  += sizeof(long)
    dec %rax
    jne .Louter

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size lower_bound, .-lower_bound
