/* heat3d.S
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * Runs 2*tsteps half-steps, alternating source/destination between
 * A and B.  Each half-step updates the interior points
 * 1 <= i,j,k <= n-2 of the destination from the source with
 *     dst = src + 0.125 * (D_i src + D_j src + D_k src).
 * Boundary elements are never written.
 *
 * Register use inside the loops:
 *   rdi  half-step counter (counts down from 2*tsteps)
 *   rsi  n
 *   rdx  source base,  rcx  destination base (swapped each half-step)
 *   r8 = i, r9 = j, r10 = k, r11 = k-loop bound
 *   r15 = 8*n*n (bytes per i-plane)
 *   rax  source line (i,j,0)
 *   rbx  source line (i-1,j,0)
 *   rbp  source line (i+1,j,0)
 *   r12  source line (i,j-1,0)
 *   r13  source line (i,j+1,0)
 *   r14  destination line (i,j,0)
 *   ymm15 = 0.125 broadcast; ymm0-ymm5 temporaries
 */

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

    addq    %rdi, %rdi                  /* 2*tsteps half-steps           */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15                    /* r15 = 8*n*n bytes per i-plane */
    vbroadcastsd .LC0(%rip), %ymm15     /* 0.125                         */

.halfstep:
    movq    $1, %r8                     /* i = 1                         */
.iloop:
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8
    jge     .idone                      /* while i < n-1                 */
    movq    $1, %r9                     /* j = 1                         */
.jloop:
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r9
    jge     .jdone                      /* while j < n-1                 */

    /* element index of (i,j,0) = (i*n + j)*n */
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r14         /* dst line (i,j,0)              */
    leaq    (%rdx,%rax,8), %rax         /* src line (i,j,0)              */
    movq    %rax, %rbx
    subq    %r15, %rbx                  /* src line (i-1,j,0)            */
    leaq    (%rax,%r15), %rbp           /* src line (i+1,j,0)            */
    movq    %rsi, %r10
    shlq    $3, %r10                    /* 8*n                           */
    movq    %rax, %r12
    subq    %r10, %r12                  /* src line (i,j-1,0)            */
    leaq    (%rax,%r10), %r13           /* src line (i,j+1,0)            */

    movq    $1, %r10                    /* k = 1                         */
    leaq    -2(%rsi), %r11
    andq    $-4, %r11
    incq    %r11                        /* vector end 1+((n-2)&-4)       */

    /* vector part: 4 doubles per iteration */
.vloop:
    cmpq    %r11, %r10
    jge     .vdone
    vmovupd (%rax,%r10,8), %ymm0        /* c = centre                    */
    vaddpd  %ymm0, %ymm0, %ymm2         /* c + c                         */
    vmovupd (%rbp,%r10,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rbx,%r10,8), %ymm3, %ymm3 /* d_i                           */
    vmovupd (%r13,%r10,8), %ymm4
    vsubpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r12,%r10,8), %ymm4, %ymm4 /* d_j                           */
    vmovupd 8(%rax,%r10,8), %ymm5
    vsubpd  %ymm2, %ymm5, %ymm5
    vaddpd  -8(%rax,%r10,8), %ymm5, %ymm5 /* d_k                         */
    vaddpd  %ymm4, %ymm3, %ymm3         /* d_i + d_j                     */
    vaddpd  %ymm5, %ymm3, %ymm3         /* (d_i + d_j) + d_k             */
    vmulpd  %ymm15, %ymm3, %ymm3        /* * 0.125                       */
    vaddpd  %ymm0, %ymm3, %ymm3         /* + c                           */
    vmovupd %ymm3, (%r14,%r10,8)
    addq    $4, %r10
    jmp     .vloop
.vdone:

    /* scalar part: remaining k while k < n-1 */
    leaq    -1(%rsi), %r11
.sloop:
    cmpq    %r11, %r10
    jge     .kdone
    vmovsd  (%rax,%r10,8), %xmm0        /* c                             */
    vaddsd  %xmm0, %xmm0, %xmm2         /* c + c                         */
    vmovsd  (%rbp,%r10,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rbx,%r10,8), %xmm3, %xmm3 /* d_i                           */
    vmovsd  (%r13,%r10,8), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r12,%r10,8), %xmm4, %xmm4 /* d_j                           */
    vmovsd  8(%rax,%r10,8), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5
    vaddsd  -8(%rax,%r10,8), %xmm5, %xmm5 /* d_k                         */
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r10,8)
    incq    %r10
    jmp     .sloop
.kdone:
    incq    %r9
    jmp     .jloop
.jdone:
    incq    %r8
    jmp     .iloop
.idone:

    xchgq   %rdx, %rcx                  /* swap source and destination   */
    decq    %rdi
    jne     .halfstep

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
