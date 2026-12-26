    .text
    .globl lower_bound
    .type lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#   r10 = key, r11 = lo, rax = hi, r9 = mid
lower_bound:
    testq %rdx, %rdx
    je .Ldone
.Lkey_loop:
    movq (%rcx), %r10            # r10 = key
    xorl %r11d, %r11d            # lo = 0
    movq %rdi, %rax              # hi = n

    # Invariant here: lo < hi (initially 0 < n since n >= 1)
.Lsearch_loop:
    leaq (%r11,%rax), %r9        # mid = lo + hi (cannot overflow)
    shrq $1, %r9                 # mid >>= 1  => lo <= mid < hi
    cmpq (%rsi,%r9,8), %r10      # signed: key vs sorted[mid]
    jg .Lgo_right                # sorted[mid] < key  =>  lo = mid + 1
    movq %r9, %rax               # else hi = mid (handles equality: keeps first)
    jmp .Lsearch_test
.Lgo_right:
    leaq 1(%r9), %r11            # lo = mid + 1
.Lsearch_test:
    cmpq %rax, %r11
    jb .Lsearch_loop             # while lo < hi

    movq %r11, (%r8)             # *idx = lo
    addq $8, %rcx                # keys++
    addq $8, %r8                 # idx++
    decq %rdx                    # q--
    jne .Lkey_loop
.Ldone:
    ret
    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
