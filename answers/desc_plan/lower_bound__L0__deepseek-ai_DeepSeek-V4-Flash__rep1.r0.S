.globl lower_bound

lower_bound:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to safe registers
    movq %rdx, %r12          # q
    movq %rcx, %r13          # keys pointer
    movq %r8,  %rbx          # idx pointer
    movq %rdi, %r15          # n

    // Outer loop setup
    xorl %r14d, %r14d        # t = 0

outer_loop:
    cmpq %r12, %r14
    jge  outer_done          # if t >= q, done

    // Load current key
    movq (%r13), %r9         # key = keys[t]

    // Inner binary search setup
    xorl %eax, %eax          # lo = 0
    movq %r15, %rdx          # hi = n

inner_loop:
    cmpq %rdx, %rax
    jge  inner_done          # lo >= hi => exit

    // mid = lo + (hi - lo) / 2
    movq %rdx, %rcx
    subq %rax, %rcx          # hi - lo
    shrq $1, %rcx
    addq %rax, %rcx          # rcx = mid

    // Load sorted[mid]
    movq (%rsi,%rcx,8), %r8  

    // if sorted[mid] < key: lo = mid+1 else hi = mid
    cmpq %r9, %r8
    jge  else_path
    leaq 1(%rcx), %rax       # lo = mid + 1
    jmp  inner_loop

else_path:
    movq %rcx, %rdx          # hi = mid
    jmp  inner_loop

inner_done:
    // store result
    movq %rax, (%rbx)

    // advance pointers and counter
    addq $8, %r13
    addq $8, %rbx
    incl %r14d
    jmp  outer_loop

outer_done:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
