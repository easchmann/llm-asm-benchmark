/* jacobi2d.S */
.globl jacobi2d

.text

.align 16
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2

/* void jacobi2d(long tsteps, long n, double *A, double *B) */
.type jacobi2d, @function
jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14          /* tsteps */
    movq %rsi, %r15          /* n */

    /* Broadcast 0.2 into ymm15 */
    vbroadcastsd .LC0(%rip), %ymm15

    /* r13 = n - 2  (number of interior columns/rows) */
    leaq -2(%r15), %r13

    /* rax = 1 + ((n-2) & -4)  -> end of vector part */
    movq %r13, %rax
    andq $-4, %rax
    addq $1, %rax

    /* r12 = step size in bytes: 8 * n */
    leaq (,%r15,8), %r12

    /* Set up loop over half-steps: total = 2 * tsteps */
    leaq (%r14,%r14), %r14

.Lstep_loop:
    /* rdi = source (A or B) ; rsi = destination */
    /* We will keep source in r8? Instead use registers: */
    /* rdi = source, rsi = destination, but we also need rdi for tsteps.
       We'll use rbx as source, rcx as destination? rcx gets clobbered.
       Actually initially: rdx=A, rcx=B. We'll use rdx/rcx as pair. */
    /* But we'll swap them each step. */

    /* Prepare row pointers for row i=1 */
    /* source row i = rdx + 8*n */
    leaq (%rdx,%r12), %r8      /* r8 = row i source */
    movq %rdx, %rbx            /* rbx = row i-1 source */
    leaq (%rdx,%r12,2), %r9    /* r9 = row i+1 source */
    leaq (%rcx,%r12), %r10     /* r10 = row i dest */

    /* row index i from 1 to n-2 inclusive */
    movq $1, %r11              /* i = 1 */

.Lrow_loop:
    cmpq %r13, %r11
    jae .Lrow_done

    /* vector part: j from 1 to vector_end-1 (exclusive) */
    movq $1, %rdi              /* j = 1 */

    cmpq %rax, %rdi
    jge .Lscalar_only

.Lvec_loop:
    /* load neighbours: up, down, left, right, centre */
    vmovupd (%rbx,%rdi,8), %ymm0       /* up */
    vmovupd (%r9,%rdi,8), %ymm1        /* down */
    vaddpd %ymm1, %ymm0, %ymm0

    vmovupd -8(%r8,%rdi,8), %ymm1      /* left */
    vaddpd %ymm1, %ymm0, %ymm0

    vmovupd 8(%r8,%rdi,8), %ymm1       /* right */
    vaddpd %ymm1, %ymm0, %ymm0

    vmovupd (%r8,%rdi,8), %ymm1        /* centre */
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi,8)

    addq $4, %rdi
    cmpq %rax, %rdi
    jl .Lvec_loop

.Lscalar_only:
    /* scalar tail */
.Lscalar_loop:
    cmpq %r15, %rdi
    jge .Lrow_done

    vmovsd (%rbx,%rdi,8), %xmm0
    vaddsd (%r9,%rdi,8), %xmm0, %xmm0
    vaddsd -8(%r8,%rdi,8), %xmm0, %xmm0
    vaddsd 8(%r8,%rdi,8), %xmm0, %xmm0
    vaddsd (%r8,%rdi,8), %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rdi,8)

    incq %rdi
    jmp .Lscalar_loop

.Lrow_done:
    /* advance row pointers by 8*n */
    addq %r12, %rbx
    addq %r12, %r8
    addq %r12, %r9
    addq %r12, %r10

    incq %r11
    jmp .Lrow_loop

    /* after all rows, swap source/destination */
    xchgq %rdx, %rcx

    decq %r14
    jnz .Lstep_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits
