    .text
    .globl heat3d
    .type   heat3d, @function
    .p2align 4

/*
    Stack slots (from rsp, after prologue):
      0 : A (original pointer)
      8 : B (original pointer)
     16 : IC (i-loop countdown)
     24 : JC (j-loop countdown)
     32 : NM2 (n-2)
     40 : VF (vector count = (n-2)>>2)
     48 : RS (scalar remainder = (n-2)&3)
*/

.macro SWEEP
    /* r14 = source base, r15 = destination base (set by caller) */
    movq    %rsi, %rdx
    subq    $2, %rdx
    movq    %rdx, 32(%rsp)          /* NM2 = n-2 */
    movq    %rdx, 16(%rsp)          /* IC  = n-2 */
    movq    %rdx, 24(%rsp)          /* JC  = n-2 */
    shrq    $2, %rdx
    movq    %rdx, 40(%rsp)          /* VF  = (n-2)>>2 */
    movq    32(%rsp), %rdx
    andq    $3, %rdx
    movq    %rdx, 48(%rsp)          /* RS  = (n-2)&3 */

    /* r8 = source + si + sj + 8  -> element (1,1,1) of source */
    leaq    (%r14,%r13), %r8
    leaq    8(%r8,%r12), %r8
    /* rbp = destination + si + sj + 8 -> element (1,1,1) of dest */
    leaq    (%r15,%r13), %rbp
    leaq    8(%rbp,%r12), %rbp

.LI\@:
    movq    32(%rsp), %rdx          /* NM2 */
    movq    %rdx, 24(%rsp)          /* JC  = n-2 */
.LJ\@:
    /* row setup: neighbor row pointers relative to center row r8,
       rax = byte offset of current k within the row (starts at k=1) */
    leaq    (%r8,%r13), %r9         /* row i+1 */
    movq    %r8, %r10
    subq    %r13, %r10              /* row i-1 */
    leaq    (%r8,%r12), %r11        /* row j+1 */
    movq    %r8, %rbx
    subq    %r12, %rbx              /* row j-1 */
    xorl    %eax, %eax              /* cursor offset = 0 (k = 1) */

    /* vector part: F groups of 4 doubles */
    movq    40(%rsp), %rdx
    testq   %rdx, %rdx
    je      .LS\@
.LV\@:
    vmovupd (%r8,%rax),  %ymm0      /* center        */
    vmovupd -8(%r8,%rax), %ymm1     /* k-1           */
    vmovupd 8(%r8,%rax), %ymm2      /* k+1           */
    vmovupd (%r9,%rax),  %ymm3      /* i+1           */
    vmovupd (%r10,%rax), %ymm4      /* i-1           */
    vmovupd (%r11,%rax), %ymm5      /* j+1           */
    vmovupd (%rbx,%rax), %ymm6      /* j-1           */
    vaddpd  %ymm2, %ymm1, %ymm1     /* (k-1)+(k+1)   */
    vaddpd  %ymm4, %ymm3, %ymm3     /* (i+1)+(i-1)   */
    vaddpd  %ymm6, %ymm5, %ymm5     /* (j+1)+(j-1)   */
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm0     /* 2*center      */
    vaddpd  %ymm1, %ymm0, %ymm0     /* 2c + all pairs */
    vmulpd  %ymm12, %ymm0, %ymm0    /* * 0.125       */
    vmovupd %ymm0, (%rbp,%rax)
    addq    $32, %rax
    decq    %rdx
    jnz     .LV\@

.LS\@:
    /* scalar remainder: R doubles */
    movq    48(%rsp), %rcx
    testq   %rcx, %rcx
    je      .LE\@
.LSCL\@:
    vmovsd  (%r8,%rax),  %xmm0
    vmovsd  -8(%r8,%rax), %xmm1
    vmovsd  8(%r8,%rax), %xmm2
    vmovsd  (%r9,%rax),  %xmm3
    vmovsd  (%r10,%rax), %xmm4
    vmovsd  (%r11,%rax), %xmm5
    vmovsd  (%rbx,%rax), %xmm6
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm0     /* 2*center */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .LSCL\@
.LE\@:
    /* advance to next j row */
    addq    %r12, %r8
    addq    %r12, %rbp
    decq    24(%rsp)
    jnz     .LJ\@
    /* advance to next i row: += si - (n-2)*sj = 2*sj */
    leaq    (%r8,%r12,2), %r8
    leaq    (%rbp,%r12,2), %rbp
    decq    16(%rsp)
    jnz     .LI\@
.endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $56, %rsp

    movq    %rdx, 0(%rsp)           /* A */
    movq    %rcx, 8(%rsp)           /* B */

    /* r12 = sj = 8*n, r13 = si = 8*n*n (64-bit imul) */
    movq    %rsi, %r12
    shlq    $3, %r12
    movq    %r12, %r13
    imulq   %rsi, %r13

    /* ymm12 = broadcast 0.125 (low lane also usable as scalar) */
    vbroadcastsd .LC0(%rip), %ymm12

.Ltime:
    /* sweep 1: B <- f(A) */
    movq    0(%rsp), %r14
    movq    8(%rsp), %r15
    SWEEP
    /* sweep 2: A <- f(B) */
    movq    8(%rsp), %r14
    movq    0(%rsp), %r15
    SWEEP
    decq    %rdi
    jnz     .Ltime

    addq    $56, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
