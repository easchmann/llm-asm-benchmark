    .text
    .globl sort8
    .type sort8, @function

sort8:
    // rdi = n (multiple of 8)
    // rsi = a

    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // rdi = number of groups = n/8
    shrq $3, %rdi
    xorl %ecx, %ecx          // group index

.Lgroup_loop:
    // Base pointer for this group
    leaq (%rsi,%rcx,8), %rax

    // Load 8 longs into xmm0-xmm7
    movq 0(%rax), %xmm0
    movq 8(%rax), %xmm1
    movq 16(%rax), %xmm2
    movq 24(%rax), %xmm3
    movq 32(%rax), %xmm4
    movq 40(%rax), %xmm5
    movq 48(%rax), %xmm6
    movq 56(%rax), %xmm7

    // 8-element sorting network, 19 comparators using SSE2
    // each comparator:  cmp a,b ; min->a ; max->b

    // (0,1)
    movdqa %xmm0, %xmm8
    movdqa %xmm1, %xmm9
    pminuq %xmm1, %xmm0
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm1

    // (2,3)
    movdqa %xmm2, %xmm8
    movdqa %xmm3, %xmm9
    pminuq %xmm3, %xmm2
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm3

    // (4,5)
    movdqa %xmm4, %xmm8
    movdqa %xmm5, %xmm9
    pminuq %xmm5, %xmm4
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm5

    // (6,7)
    movdqa %xmm6, %xmm8
    movdqa %xmm7, %xmm9
    pminuq %xmm7, %xmm6
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm7

    // (0,2)
    movdqa %xmm0, %xmm8
    movdqa %xmm2, %xmm9
    pminuq %xmm2, %xmm0
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm2

    // (1,3)
    movdqa %xmm1, %xmm8
    movdqa %xmm3, %xmm9
    pminuq %xmm3, %xmm1
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm3

    // (4,6)
    movdqa %xmm4, %xmm8
    movdqa %xmm6, %xmm9
    pminuq %xmm6, %xmm4
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm6

    // (5,7)
    movdqa %xmm5, %xmm8
    movdqa %xmm7, %xmm9
    pminuq %xmm7, %xmm5
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm7

    // (0,4)
    movdqa %xmm0, %xmm8
    movdqa %xmm4, %xmm9
    pminuq %xmm4, %xmm0
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm4

    // (1,5)
    movdqa %xmm1, %xmm8
    movdqa %xmm5, %xmm9
    pminuq %xmm5, %xmm1
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm5

    // (2,6)
    movdqa %xmm2, %xmm8
    movdqa %xmm6, %xmm9
    pminuq %xmm6, %xmm2
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm6

    // (3,7)
    movdqa %xmm3, %xmm8
    movdqa %xmm7, %xmm9
    pminuq %xmm7, %xmm3
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm7

    // (0,1)
    movdqa %xmm0, %xmm8
    movdqa %xmm1, %xmm9
    pminuq %xmm1, %xmm0
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm1

    // (2,3)
    movdqa %xmm2, %xmm8
    movdqa %xmm3, %xmm9
    pminuq %xmm3, %xmm2
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm3

    // (4,5)
    movdqa %xmm4, %xmm8
    movdqa %xmm5, %xmm9
    pminuq %xmm5, %xmm4
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm5

    // (6,7)
    movdqa %xmm6, %xmm8
    movdqa %xmm7, %xmm9
    pminuq %xmm7, %xmm6
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm7

    // (0,2)
    movdqa %xmm0, %xmm8
    movdqa %xmm2, %xmm9
    pminuq %xmm2, %xmm0
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm2

    // (1,3)
    movdqa %xmm1, %xmm8
    movdqa %xmm3, %xmm9
    pminuq %xmm3, %xmm1
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm3

    // (4,6)
    movdqa %xmm4, %xmm8
    movdqa %xmm6, %xmm9
    pminuq %xmm6, %xmm4
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm6

    // (5,7)
    movdqa %xmm5, %xmm8
    movdqa %xmm7, %xmm9
    pminuq %xmm7, %xmm5
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm7

    // (0,1)
    movdqa %xmm0, %xmm8
    movdqa %xmm1, %xmm9
    pminuq %xmm1, %xmm0
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm1

    // (2,3)
    movdqa %xmm2, %xmm8
    movdqa %xmm3, %xmm9
    pminuq %xmm3, %xmm2
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm3

    // (4,5)
    movdqa %xmm4, %xmm8
    movdqa %xmm5, %xmm9
    pminuq %xmm5, %xmm4
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm5

    // (6,7)
    movdqa %xmm6, %xmm8
    movdqa %xmm7, %xmm9
    pminuq %xmm7, %xmm6
    pmaxuq %xmm9, %xmm8
    movdqa %xmm8, %xmm7

    // Store sorted block
    movq %xmm0, 0(%rax)
    movq %xmm1, 8(%rax)
    movq %xmm2, 16(%rax)
    movq %xmm3, 24(%rax)
    movq %xmm4, 32(%rax)
    movq %xmm5, 40(%rax)
    movq %xmm6, 48(%rax)
    movq %xmm7, 56(%rax)

    // Next group
    incq %rcx
    decq %rdi
    jnz .Lgroup_loop

    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
    .size sort8, .-sort8
