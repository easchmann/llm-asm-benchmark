.globl histogram
.type histogram, @function
histogram:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Map arguments */
    movq %rdi, %r12        /* n */
    movq %rsi, %r13        /* data */
    movq %rdx, %r14        /* nbins */
    movq %rcx, %r15        /* hist */

    /* Zero out histogram */
    vpxor %ymm0, %ymm0, %ymm0     /* ymm0 = 0 */

    /* number of full 4-long chunks */
    movq %r14, %rbx
    shrq $2, %rbx                  /* rbx = nbins / 4 */

    /* loop over full chunks */
    xorl %eax, %eax
.Lzero_loop:
    cmpq %rbx, %rax
    jae .Lzero_tail
    /* compute byte offset = rax * 32 */
    leaq (%rax,%rax,4), %r11       /* r11 = rax * 5 */
    shlq $3, %r11                  /* r11 = rax * 40? no, need *32 */
    /* Actually simpler: use shift on rax directly but preserve it */
    movq %rax, %r11
    shlq $5, %r11                  /* r11 = rax * 32 */
    vmovdqu %ymm0, (%r15,%r11)
    incq %rax
    jmp .Lzero_loop

.Lzero_tail:
    /* handle remaining 1–3 elements */
    movq %r14, %rax
    andq $3, %rax                  /* rax = nbins % 4 */
    testq %rax, %rax
    je .Lzero_done

    /* start = hist + (nbins - rem) * 8 */
    movq %r14, %rcx
    subq %rax, %rcx                /* rcx = nbins - rem */
    leaq (%r15,%rcx,8), %rcx       /* pointer to start of tail */
.Lzero_tail_loop:
    movq $0, (%rcx)
    addq $8, %rcx
    decq %rax
    jne .Lzero_tail_loop

.Lzero_done:
    /* Now accumulate */
    xorl %r10d, %r10d              /* i = 0 */
    movq %r12, %rbx
    shrq $2, %rbx                  /* rbx = n / 4 */

    /* main accumulation loop, 4 elements per iteration */
.Laccum_loop:
    cmpq %rbx, %r10
    jae .Laccum_tail

    /* process data[4*i .. 4*i+3] */
    movq %r10, %r11
    shlq $5, %r11                  /* r11 = i * 32 (byte offset into data) */

    movq (%r13,%r11), %rax
    incq (%r15,%rax,8)
    movq 8(%r13,%r11), %rax
    incq (%r15,%rax,8)
    movq 16(%r13,%r11), %rax
    incq (%r15,%rax,8)
    movq 24(%r13,%r11), %rax
    incq (%r15,%rax,8)

    incq %r10
    jmp .Laccum_loop

.Laccum_tail:
    /* handle remaining 0–3 elements */
    movq %r12, %rax
    andq $3, %rax                  /* rax = n % 4 */
    testq %rax, %rax
    je .Ldone

    /* start = data + (n - rem) * 8 */
    movq %r12, %rcx
    subq %rax, %rcx                /* rcx = n - rem */
    leaq (%r13,%rcx,8), %rcx       /* pointer to start of tail data */

.Laccum_tail_loop:
    movq (%rcx), %r11
    incq (%r15,%r11,8)
    addq $8, %rcx
    decq %rax
    jne .Laccum_tail_loop

.Ldone:
    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
.size histogram, .-histogram
