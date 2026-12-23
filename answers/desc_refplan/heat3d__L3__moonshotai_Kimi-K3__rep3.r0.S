/* heat3d — 3D 7-point heat stencil, tsteps iterations (2*tsteps half-steps)
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * Register use inside the kernel:
 *   rdi  half-step counter (= 2*tsteps)
 *   rsi  n
 *   rdx  source array      rcx  destination array (swapped each half-step)
 *   r8   i                 r9   j                 r10  k
 *   r11  k bound (vector bound, then n-1 for the scalar part)
 *   r15  8*n*n  (bytes per i-plane)
 *   rax  source line (i,j,0)      r14  destination line (i,j,0)
 *   rbx  line (i-1,j,0)           rbp  line (i+1,j,0)
 *   r12  line (i,j-1,0)           r13  line (i,j+1,0)
 *   ymm15 = 0.125 broadcast, ymm0-ymm7 temporaries
 *
 * Stack locals (after 6 pushes, sub $24):
 *   0(%rsp)  = n-1                  bound for i, j and scalar k
 *   8(%rsp)  = 1 + ((n-2) & -4)     vector k bound
 *   16(%rsp) = 8*n                  line stride in bytes
 */

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp

    add     %rdi, %rdi                  /* 2*tsteps half-steps */

    vbroadcastsd .LC0(%rip), %ymm15     /* 0.125 in all four lanes */

    mov     %rsi, %r15
    imul    %rsi, %r15                  /* n*n */
    shl     $3, %r15                    /* 8*n*n bytes per i-plane */

    lea     -1(%rsi), %rax
    mov     %rax, 0(%rsp)               /* n-1 */
    lea     -2(%rsi), %rax
    and     $-4, %rax
    inc     %rax
    mov     %rax, 8(%rsp)               /* 1 + ((n-2) & -4) */
    lea     (,%rsi,8), %rax
    mov     %rax, 16(%rsp)              /* 8*n */

    .p2align 4
.Lhalfstep:
    mov     $1, %r8                     /* i = 1 */
.Li_loop:
    mov     $1, %r9                     /* j = 1 */
.Lj_loop:
    /* element offset of (i,j,0): (i*n + j)*n */
    mov     %r8, %rax
    imul    %rsi, %rax
    add     %r9, %rax
    imul    %rsi, %rax

    lea     (%rcx,%rax,8), %r14         /* destination line (i,j,0) */
    lea     (%rdx,%rax,8), %rax         /* source line (i,j,0) */
    mov     16(%rsp), %r10              /* 8*n */
    lea     (%rax,%r10), %r13           /* line (i,j+1,0) */
    lea     (%rax,%r15), %rbp           /* line (i+1,j,0) */
    mov     %rax, %rbx
    sub     %r15, %rbx                  /* line (i-1,j,0) */
    mov     %rax, %r12
    sub     %r10, %r12                  /* line (i,j-1,0) */

    mov     $1, %r10                    /* k = 1 */
    mov     8(%rsp), %r11               /* vector bound */
    cmp     %r11, %r10
    jge     .Lscalar

    .p2align 4
.Lvec_loop:
    vmovupd (%rax,%r10,8), %ymm0        /* c      = (i,j,k)   */
    vmovupd 8(%rax,%r10,8), %ymm1       /* east   = (i,j,k+1) */
    vmovupd -8(%rax,%r10,8), %ymm2      /* west   = (i,j,k-1) */
    vmovupd (%rbx,%r10,8), %ymm3        /* north  = (i-1,j,k) */
    vmovupd (%rbp,%r10,8), %ymm4        /* south  = (i+1,j,k) */
    vmovupd (%r12,%r10,8), %ymm5        /* top    = (i,j-1,k) */
    vmovupd (%r13,%r10,8), %ymm6        /* bottom = (i,j+1,k) */

    vaddpd  %ymm0, %ymm0, %ymm7         /* c+c */

    vsubpd  %ymm7, %ymm4, %ymm4         /* south - 2c */
    vaddpd  %ymm3, %ymm4, %ymm4         /* d_i = north - 2c + south */
    vsubpd  %ymm7, %ymm6, %ymm6         /* bottom - 2c */
    vaddpd  %ymm5, %ymm6, %ymm6         /* d_j = top - 2c + bottom */
    vsubpd  %ymm7, %ymm1, %ymm1         /* east - 2c */
    vaddpd  %ymm2, %ymm1, %ymm1         /* d_k = west - 2c + east */

    vmulpd  %ymm15, %ymm4, %ymm4        /* 0.125*d_i */
    vaddpd  %ymm0, %ymm4, %ymm4         /* c + 0.125*d_i */
    vmulpd  %ymm15, %ymm6, %ymm6        /* 0.125*d_j */
    vaddpd  %ymm6, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm1, %ymm1        /* 0.125*d_k */
    vaddpd  %ymm1, %ymm4, %ymm4

    vmovupd %ymm4, (%r14,%r10,8)

    add     $4, %r10
    cmp     %r11, %r10
    jl      .Lvec_loop

.Lscalar:
    mov     0(%rsp), %r11               /* n-1 */
    cmp     %r11, %r10
    jge     .Lline_done

    .p2align 4
.Lscal_loop:
    vmovsd  (%rax,%r10,8), %xmm0        /* c      */
    vmovsd  8(%rax,%r10,8), %xmm1       /* east   */
    vmovsd  -8(%rax,%r10,8), %xmm2      /* west   */
    vmovsd  (%rbx,%r10,8), %xmm3        /* north  */
    vmovsd  (%rbp,%r10,8), %xmm4        /* south  */
    vmovsd  (%r12,%r10,8), %xmm5        /* top    */
    vmovsd  (%r13,%r10,8), %xmm6        /* bottom */

    vaddsd  %xmm0, %xmm0, %xmm7         /* c+c */

    vsubsd  %xmm7, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4         /* d_i */
    vsubsd  %xmm7, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6         /* d_j */
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1         /* d_k */

    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4         /* c + 0.125*d_i */
    vmulsd  %xmm15, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4

    vmovsd  %xmm4, (%r14,%r10,8)

    inc     %r10
    cmp     %r11, %r10
    jl      .Lscal_loop

.Lline_done:
    inc     %r9
    cmp     0(%rsp), %r9                /* j < n-1 ? */
    jl      .Lj_loop

    inc     %r8
    cmp     0(%rsp), %r8                /* i < n-1 ? */
    jl      .Li_loop

    /* swap source and destination */
    mov     %rdx, %rax
    mov     %rcx, %rdx
    mov     %rax, %rcx

    dec     %rdi
    jne     .Lhalfstep

    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .p2align 3
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
