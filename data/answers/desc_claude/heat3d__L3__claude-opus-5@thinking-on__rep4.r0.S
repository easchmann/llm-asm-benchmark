/* heat3d: PolyBench-style 3-D 7-point Jacobi heat stencil, AVX implementation
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *     for (i=1;i<n-1;i++) for (j=1;j<n-1;j++) for (k=1;k<n-1;k++)
 *       B[i][j][k] = 0.125*(A[i+1][j][k] - 2.0*A[i][j][k] + A[i-1][j][k])
 *                  + 0.125*(A[i][j+1][k] - 2.0*A[i][j][k] + A[i][j-1][k])
 *                  + 0.125*(A[i][j][k+1] - 2.0*A[i][j][k] + A[i][j][k-1])
 *                  + A[i][j][k];
 *     ... same with A and B exchanged ...
 *   }
 *
 * Register usage (inner "k" loop):
 *   rax = &src(i,j,k)                (centre pointer)
 *   rbx = rax - s_i                  (=> (i-1) at (rbx), (i+1) at (rbx,r15,2))
 *   rcx = rax - s_j                  (=> (j-1) at (rcx), (j+1) at (rcx,r14,2))
 *   rsi = &dst(i,j,k)
 *   rdx = remaining k count
 *   r14 = s_j = 8*n                  r15 = s_i = 8*n*n
 * Outer loops:
 *   r9  = &src(i,j,0)   r10 = &dst(i,j,0)
 *   r11 = j counter     r12 = i counter    r13 = m = n-2
 *   0(%rsp) = 2*tsteps phase counter, 8(%rsp) = src base, 16(%rsp) = dst base
 * ymm15 = 0.125 (bcast), ymm14 = 2.0 (bcast)
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

/* one 4-wide (256-bit) stencil step at byte offset \off from the pointers */
.macro VBODY off
    vmovupd \off(%rax), %ymm0                /* c                 */
    vmulpd  %ymm14, %ymm0, %ymm1             /* 2*c               */

    vmovupd \off(%rbx,%r15,2), %ymm2         /* A[i+1][j][k]      */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  \off(%rbx), %ymm2, %ymm2         /* + A[i-1][j][k]    */
    vmulpd  %ymm15, %ymm2, %ymm2             /* * 0.125           */

    vmovupd \off(%rcx,%r14,2), %ymm3         /* A[i][j+1][k]      */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  \off(%rcx), %ymm3, %ymm3         /* + A[i][j-1][k]    */
    vmulpd  %ymm15, %ymm3, %ymm3

    vmovupd \off+8(%rax), %ymm4              /* A[i][j][k+1]      */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  \off-8(%rax), %ymm4, %ymm4       /* + A[i][j][k-1]    */
    vmulpd  %ymm15, %ymm4, %ymm4

    vaddpd  %ymm3, %ymm2, %ymm2              /* t1 + t2           */
    vaddpd  %ymm4, %ymm2, %ymm2              /* + t3              */
    vaddpd  %ymm0, %ymm2, %ymm2              /* + c               */
    vmovupd %ymm2, \off(%rsi)
.endm

/* one scalar stencil step */
.macro SBODY
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm1

    vmovsd  (%rbx,%r15,2), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2

    vmovsd  (%rcx,%r14,2), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3

    vmovsd  8(%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi)
.endm

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp

    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    lea     (%rdi,%rdi), %rax
    mov     %rax, 0(%rsp)             /* phase counter = 2*tsteps */
    mov     %rdx, 8(%rsp)             /* src base = A             */
    mov     %rcx, 16(%rsp)            /* dst base = B             */

    lea     0(,%rsi,8), %r14          /* s_j = 8*n                */
    mov     %rsi, %rax
    imul    %rsi, %rax                /* n*n                      */
    lea     0(,%rax,8), %r15          /* s_i = 8*n*n              */
    mov     %rsi, %r13
    sub     $2, %r13                  /* m = n-2  (>= 1)          */

    vbroadcastsd    cst_eighth(%rip), %ymm15
    vbroadcastsd    cst_two(%rip), %ymm14

phase_loop:
    mov     8(%rsp), %r9              /* src */
    mov     16(%rsp), %r10            /* dst */
    add     %r15, %r9                 /* + s_i  -> i = 1 */
    add     %r14, %r9                 /* + s_j  -> j = 1 */
    add     %r15, %r10
    add     %r14, %r10
    mov     %r13, %r12                /* i counter = m */

i_loop:
    mov     %r13, %r11                /* j counter = m */

j_loop:
    /* ---- set up the k loop over this row ---- */
    lea     8(%r9), %rax              /* &src(i,j,1) */
    mov     %rax, %rbx
    sub     %r15, %rbx                /* rax - s_i   */
    mov     %rax, %rcx
    sub     %r14, %rcx                /* rax - s_j   */
    lea     8(%r10), %rsi             /* &dst(i,j,1) */
    mov     %r13, %rdx                /* count = m   */

    cmp     $8, %rdx
    jb      k_vec4
k_vec8:
    VBODY   0
    VBODY   32
    add     $64, %rax
    add     $64, %rbx
    add     $64, %rcx
    add     $64, %rsi
    sub     $8, %rdx
    cmp     $8, %rdx
    jae     k_vec8

k_vec4:
    cmp     $4, %rdx
    jb      k_tail
    VBODY   0
    add     $32, %rax
    add     $32, %rbx
    add     $32, %rcx
    add     $32, %rsi
    sub     $4, %rdx

k_tail:
    test    %rdx, %rdx
    jz      k_done
k_scalar:
    SBODY
    add     $8, %rax
    add     $8, %rbx
    add     $8, %rcx
    add     $8, %rsi
    dec     %rdx
    jnz     k_scalar
k_done:

    add     %r14, %r9                 /* next j row */
    add     %r14, %r10
    dec     %r11
    jnz     j_loop

    lea     (%r9,%r14,2), %r9         /* skip j=n-1 and j=0 -> (i+1,1,0) */
    lea     (%r10,%r14,2), %r10
    dec     %r12
    jnz     i_loop

    /* swap src and dst for the next half step */
    mov     8(%rsp), %rax
    mov     16(%rsp), %rcx
    mov     %rcx, 8(%rsp)
    mov     %rax, 16(%rsp)
    decq    0(%rsp)
    jnz     phase_loop

    vzeroupper
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
cst_eighth:
    .quad   0x3fc0000000000000        /* 0.125 */
cst_two:
    .quad   0x4000000000000000        /* 2.0   */

    .section .note.GNU-stack,"",@progbits
