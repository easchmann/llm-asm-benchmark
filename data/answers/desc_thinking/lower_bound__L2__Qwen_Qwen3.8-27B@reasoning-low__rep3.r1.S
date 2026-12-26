    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */

    testq %rdx, %rdx
    jz    .Ldone

    xorq  %r12, %r12

.Louter:
    xorq  %r13, %r13
    movq  %rdi, %r14
    movq  (%rcx, %r12, 8), %r15

.Lbsearch:
    cmpq  %r14, %r13
    jge   .Lstore

    movq  %r14, %r11
    subq  %r13, %r11
    shrq  $1, %r11
    addq  %r13, %r11

    movq  (%rsi, %r11, 8), %rax
    cmpq  %r15, %rax
    jge   .Lgo_left
    leaq  1(%r11), %r13
    jmp   .Lbsearch
.Lgo_left:
    movq  %r11, %r14
    jmp   .Lbsearch

.Lstore:
    movq  %r13, (%r8, %r12, 8)
    incq  %r12
    cmpq  %rdx, %r12
    jb    .Louter
    jmp   .Ldone

.Ldone:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    ret

    .size lower_bound, .-lower_bound
