    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r11            # n
    movq %rdx, %rdi            # q (loop bound)
    xorl %r9d, %r9d            # t = 0

loop_query:
    cmpq %rdi, %r9             # if (t >= q) break
    jge done

    movq (%rcx,%r9,8), %r10    # key = keys[t]
    xorl %r12d, %r12d          # lo = 0
    movq %r11, %r13            # hi = n

while:
    cmpq %r13, %r12            # while (lo < hi)
    jge found

    movq %r13, %rax
    subq %r12, %rax            # hi - lo
    shrq $1, %rax              # (hi - lo) / 2
    addq %r12, %rax            # mid

    movq (%rsi,%rax,8), %rdx   # sorted[mid]
    cmpq %r10, %rdx            # compare sorted[mid] with key
    jl lo_gt                   # if sorted[mid] < key, lo = mid+1

    movq %rax, %r13            # hi = mid
    jmp while

lo_gt:
    leaq 1(%rax), %r12         # lo = mid + 1
    jmp while

found:
    movq %r12, (%r8,%r9,8)     # idx[t] = lo
    incq %r9
    jmp loop_query

done:
    popq %r14
    popq %r13
    popq %r12
    ret
    .size lower_bound, .-lower_bound
