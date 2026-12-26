.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %r12
    pushq %r13
    movq %rdi, %r12          // r12 = n
    testq %rdx, %rdx
    jz .Ldone

.Lloop_q:
    movq (%rcx), %r10        // r10 = key
    movl $0, %r11d           // lo = 0
    movq %r12, %rax          // hi = n

.Lwhile:
    cmpq %rax, %r11
    jge .Lstore

    movq %rax, %r13
    subq %r11, %r13
    shrq $1, %r13
    addq %r11, %r13          // r13 = mid

    movq (%rsi, %r13, 8), %rdi  // rdi = sorted[mid]
    cmpq %r10, %rdi
    jl .Lset_lo

    movq %r13, %rax          // hi = mid
    jmp .Lwhile

.Lset_lo:
    leaq 1(%r13), %r11       // lo = mid+1
    jmp .Lwhile

.Lstore:
    movq %r11, (%r8)
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz .Lloop_q

.Ldone:
    popq %r13
    popq %r12
    ret
.size lower_bound, .-lower_bound
