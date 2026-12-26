    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    vzeroupper

    /* Callee-saved long-term:
       r12 = tsteps, r13 = n, r14 = A, r15 = B
       rbp = n*n (elements per plane)
       rsi = plane step bytes = 8*n*n
       rdi = row step bytes = 8*n                                */

    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n      */
    movq    %rdx, %r14          /* A      */
    movq    %rcx, %r15          /* B      */

    movq    %r13, %rbp
    imulq   %r13, %rbp          /* rbp = n*n          */
    movq    %rbp, %rsi
    shlq    $3, %rsi            /* rsi = 8*n*n        */
    movq    %r13, %rdi
    shlq    $3, %rdi            /* rdi = 8*n          */

    /* constants */
    vbroadcastsd .LC0(%rip), %ymm10     /* 0.125 x4 */
    vbroadcastsd .LC1(%rip), %ymm11     /* -6.0  x4 */
    movsd   .LC0(%rip), %xmm12          /* 0.125    */
    movsd   .LC1(%rip), %xmm13          /* -6.0     */

    /* current src/dst pointers stored in r14/r15 (swap each pass) */

.L_TLoop:
    testq   %r12, %r12
    jle     .L_Done

    /* ----------- pass: r14 = src, r15 = dst ----------- */
    movq    $1, %rbx                    /* i = 1        */
.L_ILoop:
    cmpq    %r13, %rbx
    jge     .L_IDone

    /* rax = i*n*n   (element offset of plane) */
    movq    %rbx, %rax
    imulq   %rbp, %rax

    movq    $1, %r11                    /* j = 1        */
.L_JLoop:
    cmpq    %r13, %r11
    jge     .L_JDone

    /* rdx = i*n*n + j*n  (element offset of row) */
    movq    %r11, %rdx
    imulq   %r13, %rdx
    addq    %rax, %rdx

    /* byte address of center at k=1 */
    leaq    (%r14,%rdx,8), %rcx         /* rcx = &src[i][j][0] */
    addq    $8, %rcx                    /* rcx = &src[i][j][1] (center ptr) */

    /* dst ptr at same offset */
    leaq    (%r15,%rdx,8), %r8
    addq    $8, %r8                     /* r8  = &dst[i][j][1] */

    /* count of elements in this row body: k=1..n-2 => n-2 */
    movl    %r13d, %r9d
    subl    $2, %r9d                    /* r9 = n-2 */

    /* vectorize */
    movl    %r9d, %r10d
    shrl    $2, %r10d                   /* r10 = full vectors */
    andl    $3, %r9d                    /* r9  = tail count  */

.L_VLoop:
    testl   %r10d, %r10d
    jle     .L_VDone
    vmovupd (%rcx), %ymm0               /* c   */
    vmovupd (%rcx,%rsi), %ymm1          /* +plane */
    vmovupd -(%rcx,%rsi), %ymm2         /* -plane */
    vmovupd (%rcx,%rdi), %ymm3          /* +row   */
    vmovupd -(%rcx,%rdi), %ymm4         /* -row   */
    vmovupd 8(%rcx), %ymm5              /* +8     */
    vmovupd -8(%rcx), %ymm6             /* -8     */

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9
    vaddpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm9, %ymm7, %ymm7
    vfmadd231pd %ymm11, %ymm0, %ymm7
    vmulpd  %ymm10, %ymm7, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7
    vmovupd %ymm7, (%r8)                /* store dst */
    addq    $32, %rcx
    addq    $32, %r8
    dec     %r10d
    jmp     .L_VLoop

.L_VDone:
.L_TLoopI:
    testl   %r9d, %r9d
    jle     .L_TDone
    vmovsd  (%rcx), %xmm0
    vmovsd  (%rcx,%rsi), %xmm1
    vmovsd  -(%rcx,%rsi), %xmm2
    vmovsd  (%rcx,%rdi), %xmm3
    vmovsd  -(%rcx,%rdi), %xmm4
    vmovsd  8(%rcx), %xmm5
    vmovsd  -8(%rcx), %xmm6
    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm9, %xmm7, %xmm7
    vfmadd231sd %xmm13, %xmm0, %xmm7
    vmulsd  %xmm12, %xmm7, %xmm7
    vaddsd  %xmm0, %xmm7, %xmm7
    vmovsd  %xmm7, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    dec     %r9d
    jmp     .L_TLoopI
.L_TDone:
    incq    %r11
    jmp     .L_JLoop

.L_JDone:
    incq    %rbx
    jmp     .L_ILoop

.L_IDone:
    /* swap src/dst: r14 <-> r15 */
    movq    %r14, %rax
    movq    %r15, %r14
    movq    %rax, %r15

    decq    %r12
    jmp     .L_TLoop

.L_Done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.125
.LC1:
    .double -6.0
