    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------------- setup (order matters: %rsi = n) ---------------- */
    movq    %rsi, %r8           /* r8  = n                       */
    shlq    $3, %r8             /* r8  = 8*n        (rowbytes)   */
    movq    %r8, %r9
    imulq   %rsi, %r9           /* r9  = 8*n*n      (planebytes) */
    leaq    -2(%rsi), %r10      /* r10 = n-2        (interior extent) */
    movq    %r10, %r11
    shrq    $2, %r11            /* r11 = (n-2)>>2   (full vector trips per row) */
    movq    %r8, %rsi
    negq    %rsi                /* rsi = -rowbytes   (for j-1)   */
    movq    %r9, %rbp
    negq    %rbp                /* rbp = -planebytes (for i-1)   */
    addq    %rdi, %rdi          /* rdi = 2*tsteps   (pass count) */

    vbroadcastsd .LC0(%rip), %ymm14   /* ymm14 = [0.125,0.125,0.125,0.125] */

    /* ---------------- pass loop: src = %rdx, dst = %rcx ---------------- */
    /* 2*tsteps passes, swapping src/dst each time; first pass A -> B. */
.Lpass:
    leaq    (%rdx,%r9), %r14    /* p = src + planebytes          */
    addq    %r8, %r14           /*   + rowbytes                  */
    addq    $8, %r14            /* p = &src(1,1,1)               */
    leaq    (%rcx,%r9), %r15
    addq    %r8, %r15
    addq    $8, %r15            /* q = &dst(1,1,1)               */

    movl    $1, %ebx            /* i = 1                          */
.Li:                            /* i loop: while (i <= n-2)       */
    movq    %r10, %r12          /* j trip count = n-2             */
.Lj:                            /* j loop                         */
    movq    %r11, %r13          /* vector trip count = (n-2)>>2   */
    testq   %r13, %r13
    jz      .Lrem2

    /* ---- k vector loop: 4 doubles per iteration ----
       ymm0 = center c, ymm1 = k-1, ymm2 = j-1, ymm3 = i-1
       result = 0.125 * ( sum of 6 neighbors + 2c )                 */
.Lkv:
    vmovupd (%r14), %ymm0
    vmovupd -8(%r14), %ymm1
    vmovupd (%r14,%rsi), %ymm2
    vmovupd (%r14,%rbp), %ymm3
    vaddpd  8(%r14), %ymm1, %ymm1       /* + k+1 */
    vaddpd  (%r14,%r8), %ymm2, %ymm2    /* + j+1 */
    vaddpd  (%r14,%r9), %ymm3, %ymm3    /* + i+1 */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1         /* 6-neighbor sum */
    vaddpd  %ymm0, %ymm0, %ymm0         /* 2c */
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vmovupd %ymm1, (%r15)
    addq    $32, %r14
    addq    $32, %r15
    decq    %r13
    jnz     .Lkv

.Lrem2:                         /* remainder: 2-wide SSE step if bit 1 set */
    testl   $2, %r10d
    jz      .Lrem1
    vmovupd (%r14), %xmm0
    vmovupd -8(%r14), %xmm1
    vmovupd (%r14,%rsi), %xmm2
    vmovupd (%r14,%rbp), %xmm3
    vaddpd  8(%r14), %xmm1, %xmm1
    vaddpd  (%r14,%r8), %xmm2, %xmm2
    vaddpd  (%r14,%r9), %xmm3, %xmm3
    vaddpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm3, %xmm1, %xmm1
    vaddpd  %xmm0, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm1, %xmm1
    vmulpd  %xmm14, %xmm1, %xmm1
    vmovupd %xmm1, (%r15)
    addq    $16, %r14
    addq    $16, %r15

.Lrem1:                         /* remainder: scalar step if bit 0 set */
    testl   $1, %r10d
    jz      .Lrowend
    vmovsd  (%r14), %xmm0
    vmovsd  -8(%r14), %xmm1
    vmovsd  (%r14,%rsi), %xmm2
    vmovsd  (%r14,%rbp), %xmm3
    vaddsd  8(%r14), %xmm1, %xmm1
    vaddsd  (%r14,%r8), %xmm2, %xmm2
    vaddsd  (%r14,%r9), %xmm3, %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15)
    addq    $8, %r14
    addq    $8, %r15

.Lrowend:
    /* k phase consumed exactly n-2 elements (= rowbytes-16);
       +16 bytes moves (i,j,n-1) -> (i,j+1,1).                     */
    addq    $16, %r14
    addq    $16, %r15
    decq    %r12
    jnz     .Lj

    /* after last row p is at (i,n-1,1); +2*rowbytes -> (i+1,1,1). */
    leaq    (%r14,%r8,2), %r14
    leaq    (%r15,%r8,2), %r15
    incq    %rbx
    cmpq    %r10, %rbx
    jle     .Li

    xchgq   %rdx, %rcx          /* swap src/dst roles             */
    decq    %rdi
    jnz     .Lpass

    /* ---------------- epilogue ---------------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata.cst8,"aM",@progbits,8
    .align 8
.LC0:
    .quad   0x3FC0000000000000  /* 0.125 */

    .section .note.GNU-stack,"",@progbits
