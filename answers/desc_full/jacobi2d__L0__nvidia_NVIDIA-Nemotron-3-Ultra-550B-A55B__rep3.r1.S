.section .rodata
.align 32
CONST_0_2:
    .double 0.2

.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    movq    %rsi, %r8           /* r8 = n */
    movq    %rdi, %r9           /* r9 = tsteps */
    movq    %rdx, %r10          /* r10 = A */
    movq    %rcx, %r11          /* r11 = B */

    /* Compute stride = n*8 */
    movq    %r8, %r12
    shlq    $3, %r12            /* r12 = stride */

    /* Precompute vector_count = (n-2)/4 and remainder = (n-2)%4 */
    movq    %r8, %rax
    subq    $2, %rax            /* rax = n-2 */
    movq    %rax, %r13
    shrq    $2, %rax
    movq    %rax, %r13          /* r13 = vector_count */
    movq    %r8, %rax
    subq    $2, %rax
    andq    $3, %rax
    movq    %rax, %r14          /* r14 = remainder */

    /* Broadcast 0.2 to ymm15 */
    vbroadcastsd CONST_0_2(%rip), %ymm15

    /* Outer loop over tsteps */
    testq   %r9, %r9
    jz      .Ldone

.Louter_loop:
    /* ===== First half-step: B from A (src=r10, dst=r11) ===== */
    /* Initialize row pointers for i=1 */
    movq    %r8, %rcx
    subq    $2, %rcx            /* rcx = n-2 (row count) */
    leaq    (%r10,%r8,8), %rdx  /* src_curr = A + stride */
    movq    %r10, %rsi          /* src_prev = A */
    leaq    (%r10,%r12,2), %rdi /* src_next = A + 2*stride */
    leaq    (%r11,%r8,8), %rbx  /* dst_curr = B + stride */

.Lrow_loop1:
    /* Vectorized column loop */
    movq    $8, %rax            /* column offset for j=1 */
    movq    %r13, %r15          /* r15 = vector_count */
    testq   %r15, %r15
    jz      .Lremainder1

.Lvec_loop1:
    vmovupd (%rdx,%rax), %ymm0          /* center */
    vmovupd (%rsi,%rax), %ymm1          /* up */
    vmovupd (%rdi,%rax), %ymm2          /* down */
    vmovupd -8(%rdx,%rax), %ymm3        /* left */
    vmovupd 8(%rdx,%rax), %ymm4         /* right */
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax)
    addq    $32, %rax
    decq    %r15
    jnz     .Lvec_loop1

.Lremainder1:
    /* Scalar remainder loop */
    movq    %r14, %r15          /* r15 = remainder */
    testq   %r15, %r15
    jz      .Lrow_done1

.Lrem_loop1:
    vmovsd  (%rdx,%rax), %xmm0          /* center */
    vmovsd  (%rsi,%rax), %xmm1          /* up */
    vmovsd  (%rdi,%rax), %xmm2          /* down */
    vmovsd  -8(%rdx,%rax), %xmm3        /* left */
    vmovsd  8(%rdx,%rax), %xmm4         /* right */
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax)
    addq    $8, %rax
    decq    %r15
    jnz     .Lrem_loop1

.Lrow_done1:
    /* Advance to next row */
    leaq    (%rdx,%r8,8), %rdx
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rbx,%r8,8), %rbx
    decq    %rcx
    jnz     .Lrow_loop1

    /* ===== Second half-step: A from B (src=r11, dst=r10) ===== */
    /* Re-initialize row pointers for i=1 */
    movq    %r8, %rcx
    subq    $2, %rcx
    leaq    (%r11,%r8,8), %rdx
    movq    %r11, %rsi
    leaq    (%r11,%r12,2), %rdi
    leaq    (%r10,%r8,8), %rbx

.Lrow_loop2:
    movq    $8, %rax
    movq    %r13, %r15
    testq   %r15, %r15
    jz      .Lremainder2

.Lvec_loop2:
    vmovupd (%rdx,%rax), %ymm0
    vmovupd (%rsi,%rax), %ymm1
    vmovupd (%rdi,%rax), %ymm2
    vmovupd -8(%rdx,%rax), %ymm3
    vmovupd 8(%rdx,%rax), %ymm4
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax)
    addq    $32, %rax
    decq    %r15
    jnz     .Lvec_loop2

.Lremainder2:
    movq    %r14, %r15
    testq   %r15, %r15
    jz      .Lrow_done2

.Lrem_loop2:
    vmovsd  (%rdx,%rax), %xmm0
    vmovsd  (%rsi,%rax), %xmm1
    vmovsd  (%rdi,%rax), %xmm2
    vmovsd  -8(%rdx,%rax), %xmm3
    vmovsd  8(%rdx,%rax), %xmm4
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%rax)
    addq    $8, %rax
    decq    %r15
    jnz     .Lrem_loop2

.Lrow_done2:
    leaq    (%rdx,%r8,8), %rdx
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdi,%r8,8), %rdi
    leaq    (%rbx,%r8,8), %rbx
    decq    %rcx
    jnz     .Lrow_loop2

    /* Next time step */
    decq    %r9
    jnz     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
