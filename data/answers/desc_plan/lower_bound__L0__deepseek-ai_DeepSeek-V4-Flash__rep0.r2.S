    .text
    .globl lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # n
    movq %rdx, %r13          # q
    movq %rcx, %r14          # keys base
    movq %r8,  %r15          # idx base
    movq %rsi, %rbx          # sorted base (preserve across loop)

    xorl %r9d, %r9d          # t = 0

.Lscalar_loop:
    cmpq %r13, %r9
    jge .Ldone

    # load key = keys[t]
    movq %r9, %rax
    shlq $3, %rax
    movq (%r14,%rax), %r10   # r10 = key

    # binary search
    xorl %r11d, %r11d        # lo = 0
    movq %r12, %rdx          # hi = n

.Lbs_loop:
    cmpq %rdx, %r11
    jge .Lbs_done

    # mid = lo + (hi - lo) / 2
    movq %rdx, %rcx
    subq %r11, %rcx          # hi - lo
    shrq $1, %rcx            # >> 1
    addq %r11, %rcx          # mid

    # load sorted[mid]
    movq (%rbx,%rcx,8), %rax

    cmpq %r10, %rax
    jge .Lset_hi
    # sorted[mid] < key → lo = mid + 1
    leaq 1(%rcx), %r11
    jmp .Lbs_loop

.Lset_hi:
    movq %rcx, %rdx          # hi = mid
    jmp .Lbs_loop

.Lbs_done:
    # store result
    movq %r9, %rax
    shlq $3, %rax
    movq %r11, (%r15,%rax)

    incq %r9
    jmp .Lscalar_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
