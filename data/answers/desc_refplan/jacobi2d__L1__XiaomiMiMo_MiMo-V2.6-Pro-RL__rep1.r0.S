/* jacobi2d(tsteps, n, A, B) -  AVX / SSE2 implementation.
 *
 * Registers:
 *   rdi  = 2*tsteps (number of half sweeps: A->B, B->A, A->B, ...)
 *   rsi  = n
 *   rdx  = source matrix base   (A or B, swapped after each half sweep)
 *   rcx  = destination matrix base
 *   r13  = 1 + ((n-2) & -4)     (first column not covered by the vector loop)
 *   r8   = remaining interior rows of the current half sweep
 *   r9   = column index j
 *   r10  = source row i,  rbx = source row i-1,  r12 = source row i+1
 *   r11  = destination row i
 *   ymm15 = broadcast 0.2
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi              /* tsteps <= 0: nothing to do       */
    jle     .Ldone

    addq    %rdi, %rdi              /* rdi = 2 * tsteps half sweeps     */

    leaq    -2(%rsi), %rax          /* n - 2                            */
    andq    $-4, %rax               /* (n-2) & ~3                       */
    leaq    1(%rax), %r13           /* exclusive end of the vector part */

    vbroadcastsd .LC0(%rip), %ymm15 /* ymm15 = 0.2 0.2 0.2 0.2          */

    .balign 16, 0x90
.Lhalf:
    movq    %rdx, %rbx              /* %rbx : source row i-1            */
    leaq    (%rdx,%rsi,8), %r10     /* %r10 : source row i              */
    leaq    (%r10,%rsi,8), %r12     /* %r12 : source row i+1            */
    leaq    (%rcx,%rsi,8), %r11     /* %r11 : destination row i         */
    leaq    -2(%rsi), %r8           /* interior rows = n - 2            */

    .balign 16, 0x90
.Lrow:
    movl    $1, %r9d                /* j = 1                            */

    /* vector part: groups of 4 interior columns                       */
    .balign 16, 0x90
.Lvec:
    cmpq    %r13, %r9
    jae     .Lscalar
    vmovupd (%r10,%r9,8), %ymm0               /* centre                */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0      /* + left  (j-1)         */
    vaddpd  8(%r10,%r9,8),  %ymm0, %ymm0      /* + right (j+1)         */
    vaddpd  (%r12,%r9,8),   %ymm0, %ymm0      /* + row i+1             */
    vaddpd  (%rbx,%r9,8),   %ymm0, %ymm0      /* + row i-1             */
    vmulpd  %ymm15, %ymm0, %ymm0              /* * 0.2                 */
    vmovupd %ymm0, (%r11,%r9,8)
    addq    $4, %r9
    jmp     .Lvec

    /* scalar part: remaining interior columns                         */
    .balign 16, 0x90
.Lscalar:
    leaq    1(%r9), %rax            /* j + 1 < n  <=>  j <= n-2         */
    cmpq    %rsi, %rax
    jae     .Lrownext
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8),  %xmm0, %xmm0
    vaddsd  (%r12,%r9,8),   %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8),   %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    incq    %r9
    jmp     .Lscalar

.Lrownext:
    leaq    (%rbx,%rsi,8), %rbx     /* next row: + 8*n bytes            */
    leaq    (%r10,%rsi,8), %r10
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11
    decq    %r8
    jnz     .Lrow

    movq    %rdx, %rax              /* swap source and destination      */
    movq    %rcx, %rdx
    movq    %rax, %rcx
    decq    %rdi
    jnz     .Lhalf

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .balign  8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
