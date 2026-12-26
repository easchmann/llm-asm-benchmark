    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # n
    movq %rsi, %r15          # sorted
    movq %rdx, %r12          # q
    movq %rcx, %r13          # keys
    movq %r8, %r14           # idx
    xorq %rbp, %rbp          # t = 0

.Lquery_loop:
    cmpq %r12, %rbp
    jae .Ldone

    movq (%r13,%rbp,8), %r10 # key = keys[t]
    xorq %r11, %r11          # lo = 0
    movq %rbx, %rax          # hi = n

.Lbin_loop:
    cmpq %rax, %r11
    jge .Lstore

    movq %rax, %rdx
    subq %r11, %rdx
    shrq %rdx
    addq %r11, %rdx          # mid = lo + (hi - lo) / 2

    movq (%r15,%rdx,8), %rcx # sorted[mid]
    cmpq %r10, %rcx
    jl .Lgo_right

    movq %rdx, %rax          # hi = mid
    jmp .Lbin_loop

.Lgo_right:
    leaq 1(%rdx), %r11       # lo = mid + 1
    jmp .Lbin_loop

.Lstore:
    movq %r11, (%r14,%rbp,8) # idx[t] = lo
    incq %rbp
    jmp .Lquery_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
