/* jacobi2d.S */
    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
.align 32
.Lc_0_2:
    .double 0.2, 0.2, 0.2, 0.2

    .text
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    vzeroupper

    /* rdi = 2*tsteps */
    leaq    (%rdi,%rdi), %rdi

    /* Load 0.2 into ymm15 */
    vbroadcastsd .Lc_0_2(%rip), %ymm15

    /* r14 = n * 8 (bytes per row) */
    movq    %rsi, %r14
    shlq    $3, %r14

    /* r13 = n - 2 */
    movq    %rsi, %r13
    subq    $2, %r13

    /* compute vector end: 1 + ((n-2) & ~3) */
    movq    %r13, %rax
    andq    $-4, %rax
    addq    $1, %rax                    /* rax = 1 + ((n-2) & -4) */

.Lhalfstep_loop:
    /* swap source/dest pointers */
    xchgq   %rdx, %rcx

    /* row pointers: 
       source row i = rdx + 8*n
       dest row i = rcx + 8*n
       prev row i-1 = rdx
       next row i+1 = rdx + 16*n
    */
    leaq    (%rdx,%r14), %r10           /* r10 = src + 8*n (row i) */
    leaq    (%rcx,%r14), %r11           /* r11 = dst + 8*n (row i) */
    movq    %rdx, %rbx                  /* rbx = prev row (i-1) */
    leaq    (%rdx,%r14,2), %r12         /* r12 = src + 16*n (row i+1) */

    /* row index i = 1 */
    movq    $1, %r8

.Lrow_loop:
    cmpq    %rsi, %r8
    jge     .Lrow_done                  /* while i < n-1 */

    /* j vector start */
    movq    $1, %r9

    cmpq    %rax, %r9
    jge     .Lscalar_loop

.Lvector_loop:
    /* stencil: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j]) */
    movq    %r9, %rcx
    shlq    $3, %rcx

    /* load center */
    vmovupd (%r10,%rcx), %ymm0
    /* left */
    vmovupd -8(%r10,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* right */
    vmovupd 8(%r10,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* next row */
    vmovupd (%r12,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    /* prev row */
    vmovupd (%rbx,%rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx)

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvector_loop

.Lscalar_loop:
    cmpq    %rsi, %r9
    jge     .Lscalar_done               /* while j < n-1 */

    movq    %r9, %rcx
    shlq    $3, %rcx

    movsd   (%r10,%rcx), %xmm0          /* center */
    addsd   -8(%r10,%rcx), %xmm0        /* left */
    addsd   8(%r10,%rcx), %xmm0         /* right */
    addsd   (%r12,%rcx), %xmm0          /* next */
    addsd   (%rbx,%rcx), %xmm0          /* prev */
    mulsd   .Lc_0_2(%rip), %xmm0
    movsd   %xmm0, (%r11,%rcx)

    incq    %r9
    jmp     .Lscalar_loop

.Lscalar_done:
    /* advance row pointers by 8*n */
    addq    %r14, %r10
    addq    %r14, %r11
    addq    %r14, %r12
    addq    %r14, %rbx

    incq    %r8
    jmp     .Lrow_loop

.Lrow_done:
    decq    %rdi
    jnz     .Lhalfstep_loop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size jacobi2d, .-jacobi2d
