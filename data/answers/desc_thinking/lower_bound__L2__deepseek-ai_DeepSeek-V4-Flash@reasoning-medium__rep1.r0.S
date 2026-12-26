    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12         # n
    movq %rsi, %r13         # sorted
    movq %rdx, %r14         # q
    movq %rcx, %r15         # keys
    movq %r8,  %rbx         # idx

    xorq %r10, %r10         # t = 0
loop_t:
    cmpq %r14, %r10
    jge  done

    movq (%r15,%r10,8), %rax    # key = keys[t]

    # binary search
    xorq %rcx, %rcx         # lo = 0
    movq %r12, %rdx         # hi = n

bsearch_cond:
    cmpq %rcx, %rdx         # compare hi and lo
    jle  bsearch_done

    movq %rdx, %rsi
    subq %rcx, %rsi
    shrq $1, %rsi
    addq %rcx, %rsi         # mid = lo + (hi-lo)/2

    movq (%r13,%rsi,8), %rdi    # sorted[mid]
    cmpq %rax, %rdi
    jl   bsearch_lo_inc

    movq %rsi, %rdx         # hi = mid
    jmp  bsearch_cond

bsearch_lo_inc:
    leaq 1(%rsi), %rcx      # lo = mid + 1
    jmp  bsearch_cond

bsearch_done:
    movq %rcx, (%rbx)       # idx[t] = lo

    incq %r10
    addq $8, %rbx
    jmp  loop_t

done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
