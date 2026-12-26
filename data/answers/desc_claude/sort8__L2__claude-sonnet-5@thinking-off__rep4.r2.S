/* call-id: 355052 */
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n, rsi = a */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle  .Ldone

    xorq %r8, %r8            /* r8 = current group element-index base */
    movq %rdi, %r9           /* r9 = n */

.Lgroup_loop:
    cmpq %r9, %r8
    jge  .Ldone

    leaq (%rsi,%r8,8), %rcx   /* rcx = pointer to group start */

    movq 0(%rcx), %r10
    movq 8(%rcx), %r11
    movq 16(%rcx), %r12
    movq 24(%rcx), %r13
    movq 32(%rcx), %r14
    movq 40(%rcx), %r15
    movq 48(%rcx), %rax
    movq 56(%rcx), %rdx

    /* Batcher's 8-element sorting network, compare-swap(a,b): if a>b swap
       Using cmovg: lo = min(a,b), hi = max(a,b)
       pattern:
         mov a, tmp1
         mov b, tmp2
         cmp b, a        (compares a with b: sets flags for a - b... use cmp a,b order carefully)
       We'll implement: given regs X,Y -> want X=min, Y=max.
         cmpq %Y, %X      ; flags = X - Y
         cmovg %Y_as_min...
       To avoid confusion, use explicit temps and seteq-free approach:
         tmp = X
         cmpq %Y, %X   -> doesn't change X
         cmovg %Y, %X   ; if X>Y, X := Y  (now X = min, but we lost original X)
         cmovg %tmp, %Y ; if original X>Y, Y := original X (max)
       This requires the compare BEFORE modifying X. Since cmovg reads flags set
       by the earlier cmp, and we only overwrite X after reading tmp=X first,
       this works correctly. */

    .macro CSWAP X, Y, T
    movq \X, \T
    cmpq \Y, \X
    cmovg \Y, \X
    cmovg \T, \Y
    .endm

    CSWAP %r10, %r11, %rbx
    CSWAP %r12, %r13, %rbp
    CSWAP %r14, %r15, %rbx
    CSWAP %rax, %rdx, %rbp

    CSWAP %r10, %r12, %rbx
    CSWAP %r11, %r13, %rbp
    CSWAP %r14, %rax, %rbx
    CSWAP %r15, %rdx, %rbp

    CSWAP %r11, %r12, %rbx
    CSWAP %r15, %rax, %rbp

    CSWAP %r10, %r14, %rbx
    CSWAP %r11, %r15, %rbp
    CSWAP %r12, %rax, %rbx
    CSWAP %r13, %rdx, %rbp

    CSWAP %r12, %r14, %rbx
    CSWAP %r13, %r15, %rbp

    CSWAP %r11, %r14, %rbx
    CSWAP %r13, %rax, %rbp

    CSWAP %r13, %r14, %rbx

    .purgem CSWAP

    /* store results back: order is v0..v7 = r10,r11,r12,r13,r14,r15,rax,rdx */
    movq %r10, 0(%rcx)
    movq %r11, 8(%rcx)
    movq %r12, 16(%rcx)
    movq %r13, 24(%rcx)
    movq %r14, 32(%rcx)
    movq %r15, 40(%rcx)
    movq %rax, 48(%rcx)
    movq %rdx, 56(%rcx)

    addq $8, %r8
    jmp .Lgroup_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size sort8, .-sort8
