/* jacobi1d:  6 registers used: rdi, rsi, rdx, rcx, r8, r9, rax, ymm0-2 */
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

.text
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Convert tsteps into half-steps count */
    addq %rdi, %rdi          /* rdi = 2*tsteps */

    /* Load 3.0 (4 doubles) into ymm2 */
    vbroadcastsd .LC0(%rip), %ymm2

    /* Determine vector bounds: r8 = 1 + ((n-2) & -4) */
    leaq -2(%rsi), %rax      /* rax = n-2 */
    andq $-4, %rax           /* rax = (n-2) & ~3 */
    leaq 1(%rax), %r8        /* r8 = 1 + aligned_count */

    /* scalar upper bound: r9 = n-1 */
    leaq -1(%rsi), %r9

.Lhalf_loop:
    testq %rdi, %rdi
    jz .Ldone

    /* Vector loop: i = 1; i < r8; i+=4 */
    movq $1, %rax
.Lvector_loop:
    cmpq %r8, %rax
    jge .Lscalar_loop

    /* Load three consecutive vectors */
    vmovupd -8(%rdx,%rax,8), %ymm0      /* src[i-1..i+2] */
    vmovupd (%rdx,%rax,8), %ymm1        /* src[i..i+3]   */
    vaddpd %ymm1, %ymm0, %ymm0          /* add first two */
    vmovupd 8(%rdx,%rax,8), %ymm1       /* src[i+1..i+4] */
    vaddpd %ymm1, %ymm0, %ymm0          /* sum of three */
    vdivpd %ymm2, %ymm0, %ymm0          /* divide by 3.0 */
    vmovupd %ymm0, (%rcx,%rax,8)        /* dst[i..i+3] */

    addq $4, %rax
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %r9, %rax
    jge .Lswap

    movsd -8(%rdx,%rax,8), %xmm0        /* src[i-1] */
    addsd (%rdx,%rax,8), %xmm0          /* + src[i] */
    addsd 8(%rdx,%rax,8), %xmm0         /* + src[i+1] */
    divsd %xmm2, %xmm0                  /* /3.0 (using low double of broadcast) */
    movsd %xmm0, (%rcx,%rax,8)          /* dst[i] */

    incq %rax
    jmp .Lscalar_loop

.Lswap:
    /* swap rdx and rcx */
    xchgq %rdx, %rcx
    decq %rdi
    jmp .Lhalf_loop

.Ldone:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
