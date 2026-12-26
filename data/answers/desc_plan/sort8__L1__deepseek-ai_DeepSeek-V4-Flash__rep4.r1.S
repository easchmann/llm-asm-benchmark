    .text
    .globl sort8
sort8:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* r12 = n/8 = number of groups */
    movq %rdi, %r12
    shrq $3, %r12
    testq %r12, %r12
    jz .Ldone

    /* r13 = group index, rsi = base pointer */
    xorl %r13d, %r13d

.Lloop:
    /* rbx = a + r13*64 */
    movq %rsi, %rbx
    leaq (%rbx,%r13,8), %rbx   /* r13*8 (elements) */
    shlq $3, %rbx               /* *8 bytes = r13*64 */

    /* Load 8 elements into ymm0 (low 4) and ymm1 (high 4) */
    vmovdqu (%rbx), %ymm0
    vmovdqu 32(%rbx), %ymm1

    /* Extract elements to regular registers for clear sorting */
    vmovq %xmm0, %rax
    vpextrq $1, %xmm0, %rcx
    vpextrq $2, %xmm0, %rdx
    vpextrq $3, %xmm0, %rsi
    vmovq %xmm1, %r8
    vpextrq $1, %xmm1, %r9
    vpextrq $2, %xmm1, %r10
    vpextrq $3, %xmm1, %r11

    /* Sort 8 values in registers using a sorting network */
    /* Registers: rax, rcx, rdx, rsi, r8, r9, r10, r11 */

    /* Compare-exchange pairs */
    #define SWAP(a, b) \
        cmpq b, a; \
        jle 1f; \
        xchgq a, b; \
        1:

    /* First layer */
    cmpq %rcx, %rax
    jle 1f
    xchgq %rax, %rcx
1:
    cmpq %rdx, %rsi
    jle 1f
    xchgq %rdx, %rsi
1:
    cmpq %r9, %r8
    jle 1f
    xchgq %r8, %r9
1:
    cmpq %r11, %r10
    jle 1f
    xchgq %r10, %r11
1:

    /* Second layer */
    cmpq %rdx, %rax
    jle 1f
    xchgq %rax, %rdx
1:
    cmpq %r8, %rcx
    jle 1f
    xchgq %rcx, %r8
1:
    cmpq %r10, %rsi
    jle 1f
    xchgq %rsi, %r10
1:
    cmpq %r11, %r9
    jle 1f
    xchgq %r9, %r11
1:

    /* Third layer */
    cmpq %r8, %rax
    jle 1f
    xchgq %rax, %r8
1:
    cmpq %r9, %rcx
    jle 1f
    xchgq %rcx, %r9
1:
    cmpq %r10, %rdx
    jle 1f
    xchgq %rdx, %r10
1:
    cmpq %r11, %rsi
    jle 1f
    xchgq %rsi, %r11
1:

    /* Fourth layer */
    cmpq %r9, %rax
    jle 1f
    xchgq %rax, %r9
1:
    cmpq %r10, %rcx
    jle 1f
    xchgq %rcx, %r10
1:
    cmpq %r11, %rdx
    jle 1f
    xchgq %rdx, %r11
1:
    cmpq %r10, %rsi
    jle 1f
    xchgq %rsi, %r10
1:

    /* Fifth layer */
    cmpq %r10, %rax
    jle 1f
    xchgq %rax, %r10
1:
    cmpq %r11, %rcx
    jle 1f
    xchgq %rcx, %r11
1:
    cmpq %r11, %rdx
    jle 1f
    xchgq %rdx, %r11
1:

    /* Sixth layer */
    cmpq %r11, %rax
    jle 1f
    xchgq %rax, %r11
1:

    /* Store results back */
    movq %rax, (%rbx)
    movq %rcx, 8(%rbx)
    movq %rdx, 16(%rbx)
    movq %rsi, 24(%rbx)
    movq %r8, 32(%rbx)
    movq %r9, 40(%rbx)
    movq %r10, 48(%rbx)
    movq %r11, 56(%rbx)

    /* Advance group counter */
    incq %r13
    cmpq %r12, %r13
    jl .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
