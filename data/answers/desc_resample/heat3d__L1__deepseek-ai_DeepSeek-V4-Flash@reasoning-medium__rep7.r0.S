/* heat3d implementation for x86-64 Linux, AT&T syntax, using SSE2/AVX */

    .text
    .globl heat3d
    .type heat3d,@function

/* constant 0.125 used in the stencil */
    .section .rodata
.Lcoeff:
    .double 0.125

/*
 * Macro: perform one full stencil pass over the interior
 *        dest = 0.25*src + 0.125*(sum of 6 neighbours)
 * The source and destination arrays have the same layout and size.
 *
 * Inputs:
 *   \src    - register holding pointer to source array (e.g., r14)
 *   \dst    - register holding pointer to destination array (e.g., r15)
 * Clobbers:  r8, r9, r10, r11, rax, rdx, rsi, rdi, xmm0-xmm3
 * Preserves: rbx, r12-r15, rbp, rcx  (n2, n, tsteps, A, B, n2_8, n_8)
 * Requires:  r12 = n, rbx = n*n, rbp = n*n*8, rcx = n*8
 */
.macro STENCIL_PASS src, dst
    mov $1, %r8                /* i = 1 */
.L\@_i_loop:
    mov $1, %r9                /* j = 1 */
.L\@_j_loop:
    /* compute base address for (i,j) : src + ((i*n*n + j*n) * 8) */
    mov %r8, %rax
    imul %rbx, %rax            /* i * n*n */
    mov %r9, %rdx
    imul %r12, %rdx            /* j * n */
    add %rdx, %rax
    shl $3, %rax               /* *8 */
    add %\src, %rax            /* src + offset */
    mov %rax, %r11             /* base pointer for this (i,j) */

    mov $1, %r10               /* k = 1 */
.L\@_k_loop:
    /* q = base + k*8 */
    mov %r10, %rax
    shl $3, %rax               /* k*8 */
    add %r11, %rax             /* source address for (i,j,k) */
    mov %rax, %rsi             /* rsi = q */

    /* compute destination address: dest = q - src + dst */
    mov %rsi, %rdx
    subq %\src, %rdx
    addq %\dst, %rdx

    /* load center */
    movsd (%rsi), %xmm0

    /* accumulator for sum of neighbours */
    xorpd %xmm2, %xmm2

    /* i+1 neighbour */
    movsd (%rsi, %rbp, 1), %xmm1   /* rbp = n*n*8 */
    addsd %xmm1, %xmm2

    /* i-1 neighbour */
    mov %rsi, %rdi
    subq %rbp, %rdi
    movsd (%rdi), %xmm1
    addsd %xmm1, %xmm2

    /* j+1 neighbour */
    movsd (%rsi, %rcx, 1), %xmm1   /* rcx = n*8 */
    addsd %xmm1, %xmm2

    /* j-1 neighbour */
    mov %rsi, %rdi
    subq %rcx, %rdi
    movsd (%rdi), %xmm1
    addsd %xmm1, %xmm2

    /* k+1 neighbour */
    movsd 8(%rsi), %xmm1
    addsd %xmm1, %xmm2

    /* k-1 neighbour */
    movsd -8(%rsi), %xmm1
    addsd %xmm1, %xmm2

    /* compute 6*center */
    movsd %xmm0, %xmm3
    addsd %xmm0, %xmm3          /* 2*center */
    addsd %xmm0, %xmm3          /* 3*center */
    addsd %xmm0, %xmm3          /* 4*center */
    addsd %xmm0, %xmm3          /* 5*center */
    addsd %xmm0, %xmm3          /* 6*center */

    /* neighbours - 6*center */
    subsd %xmm3, %xmm2

    /* multiply by 0.125 */
    mulsd .Lcoeff(%rip), %xmm2

    /* add center */
    addsd %xmm0, %xmm2

    /* store result to destination */
    movsd %xmm2, (%rdx)

    /* k loop increment and test */
    inc %r10
    mov %r12, %rax
    dec %rax                    /* n-1 */
    cmp %rax, %r10              /* k < n-1 */
    jl .L\@_k_loop

    /* j loop increment and test */
    inc %r9
    mov %r12, %rax
    dec %rax
    cmp %rax, %r9
    jl .L\@_j_loop

    /* i loop increment and test */
    inc %r8
    mov %r12, %rax
    dec %rax
    cmp %rax, %r8
    jl .L\@_i_loop
.endm

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 */
heat3d:
    pushq %rbp
    movq %rsp, %rbp
    subq $8, %rsp               /* local space (not really used) */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* save arguments in callee-saved registers */
    movq %rdi, %r13             /* tsteps */
    movq %rsi, %r12             /* n */
    movq %rdx, %r14             /* A */
    movq %rcx, %r15             /* B */

    /* compute n*n  = n2 */
    movq %r12, %rax
    imulq %rax, %rax
    movq %rax, %rbx             /* rbx = n2 */

    /* compute n2_8 = n*n*8 */
    movq %rbx, %rbp
    shlq $3, %rbp               /* rbp = n2_8 */

    /* compute n_8 = n*8 */
    movq %r12, %rcx
    shlq $3, %rcx               /* rcx = n_8 */

    /* repeat tsteps times */
.Lt_loop:
    testq %r13, %r13
    jle .Ldone_t

    /* B = stencil(A) */
    STENCIL_PASS r14, r15

    /* A = stencil(B) */
    STENCIL_PASS r15, r14

    decq %r13
    jmp .Lt_loop
.Ldone_t:

    /* restore callee-saved registers and return */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    leave
    ret

    .size heat3d, .-heat3d
