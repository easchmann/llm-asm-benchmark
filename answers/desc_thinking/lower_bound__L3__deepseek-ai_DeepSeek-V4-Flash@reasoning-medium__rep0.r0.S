/* lower_bound: For each key, find first index in sorted[] where sorted[index] >= key.
   Parameters:
     rdi: n (number of elements in sorted)
     rsi: sorted (pointer to non-decreasing array of long)
     rdx: q (number of keys)
     rcx: keys (pointer to array of long)
     r8 : idx (output array of long) */

.globl lower_bound
.text

lower_bound:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx    # rbx = n
    movq %rsi, %r14    # r14 = sorted
    movq %rdx, %rbp    # rbp = q
    movq %rcx, %r12    # r12 = keys
    movq %r8, %r13     # r13 = idx

    xorl %r15d, %r15d  # i = 0
    testq %rbp, %rbp
    jle .Lend_outer

.Louter_loop:
    movq (%r12,%r15,8), %rax   # key = keys[i]
    xorl %esi, %esi            # lo = 0
    movq %rbx, %rdx            # hi = n

.Linner_loop:
    cmpq %rdx, %rsi
    jge .Linner_done           # if lo >= hi, exit

    # mid = lo + (hi - lo) / 2
    movq %rdx, %rcx
    subq %rsi, %rcx
    sarq %rcx
    addq %rsi, %rcx            # rcx = mid

    movq (%r14,%rcx,8), %rdi   # sorted[mid]
    cmpq %rax, %rdi
    jl .Lless

    movq %rcx, %rdx            # hi = mid
    jmp .Linner_loop

.Lless:
    leaq 1(%rcx), %rsi         # lo = mid + 1
    jmp .Linner_loop

.Linner_done:
    movq %rsi, (%r13,%r15,8)   # idx[i] = lo
    addq $1, %r15
    cmpq %rbp, %r15
    jl .Louter_loop

.Lend_outer:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
