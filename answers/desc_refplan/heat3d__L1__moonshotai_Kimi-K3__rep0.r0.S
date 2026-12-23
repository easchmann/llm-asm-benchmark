/* heat3d: 7-point 3D heat stencil, tsteps time steps.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B  (System V AMD64)
 *
 * The loop over tsteps is turned into a loop over 2*tsteps "half-steps"
 * (A -> B, then B -> A, ...) by swapping the source and destination
 * pointers after every sweep.  Only interior points (1..n-2 in each
 * dimension) are written; boundary elements are never stored to.
 *
 * Register use inside the loops:
 *   rdi  half-step counter (2*tsteps)
 *   rsi  n
 *   rdx  source array        rcx  destination array
 *   r8   i    r9   j    r10  k
 *   r11  vector-loop end for k = 1 + ((n-2) & -4)
 *   rax  source line (i, j, 0)
 *   r14  destination line (i, j, 0)
 *   rbx  line (i-1, j)       rbp  line (i+1, j)
 *   r12  line (i, j-1)       r13  line (i, j+1)
 *   r15  8*n*n (bytes per i-plane)
 *   ymm15  0.125 broadcast to all lanes
 *   ymm0-ymm4  temporaries
 *   (rsp)  n-1, the loop bound for i, j and k
 */

    .text
    .globl  heat3d
    .type   heat3d, @function
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    /* bound for the i, j and k loops: n-1 */
    mov     %rsi, %rax
    dec     %rax
    mov     %rax, (%rsp)

    /* half-steps = 2 * tsteps */
    add     %rdi, %rdi

    /* r15 = bytes per i-plane = 8*n*n */
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15

    /* r11 = first k handled by the scalar loop = 1 + ((n-2) & -4) */
    lea     -2(%rsi), %r11
    and     $-4, %r11
    inc     %r11

    /* ymm15 = 0.125 in every lane */
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf:
    /* for (i = 1; i < n-1; i++)   (loop runs at least once: n >= 3) */
    mov     $1, %r8
.Li:
    /* for (j = 1; j < n-1; j++) */
    mov     $1, %r9
.Lj:
    /* rax = src  + 8*((i*n + j)*n)
       r14 = dest + 8*((i*n + j)*n)                              */
    mov     %r8, %rax
    imul    %rsi, %rax              /* i*n        */
    add     %r9, %rax               /* i*n + j    */
    imul    %rsi, %rax              /* (i*n+j)*n  */
    lea     (%rcx,%rax,8), %r14     /* destination line (i, j, 0) */
    lea     (%rdx,%rax,8), %rax     /* source line      (i, j, 0) */

    /* neighbour lines */
    mov     %rax, %rbx
    sub     %r15, %rbx              /* (i-1, j, 0) */
    lea     (%rax,%r15), %rbp       /* (i+1, j, 0) */
    lea     (%rax,%rsi,8), %r13     /* (i, j+1, 0) */
    mov     %rsi, %r12
    shl     $3, %r12
    neg     %r12
    add     %rax, %r12              /* (i, j-1, 0) */

    /* ---------- vector part: k = 1, 5, 9, ... while k < r11 ------ */
    mov     $1, %r10
.Lkv:
    cmp     %r11, %r10
    jge     .Lkv_done

    vmovupd (%rax,%r10,8), %ymm0        /* c  = centre        */
    vaddpd  %ymm0, %ymm0, %ymm1         /* 2c                 */

    vmovupd (%rbp,%r10,8), %ymm2        /* (i+1, j, k)        */
    vsubpd  %ymm1, %ymm2, %ymm2         /*  - 2c              */
    vmovupd (%rbx,%r10,8), %ymm3        /* (i-1, j, k)        */
    vaddpd  %ymm3, %ymm2, %ymm2         /* d_i                */
    vmulpd  %ymm15, %ymm2, %ymm2        /* 0.125 * d_i        */
    vaddpd  %ymm2, %ymm0, %ymm4         /* c + 0.125*d_i      */

    vmovupd (%r13,%r10,8), %ymm2        /* (i, j+1, k)        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r12,%r10,8), %ymm3        /* (i, j-1, k)        */
    vaddpd  %ymm3, %ymm2, %ymm2         /* d_j                */
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4         /*  + 0.125*d_j       */

    vmovupd 8(%rax,%r10,8), %ymm2       /* (i, j, k+1)        */
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd -8(%rax,%r10,8), %ymm3      /* (i, j, k-1)        */
    vaddpd  %ymm3, %ymm2, %ymm2         /* d_k                */
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4         /*  + 0.125*d_k       */

    vmovupd %ymm4, (%r14,%r10,8)        /* store 4 interior points */

    add     $4, %r10
    jmp     .Lkv
.Lkv_done:

    /* ---------- scalar part: while k < n-1 ----------------------- */
.Lks:
    cmp     (%rsp), %r10
    jge     .Lks_done

    vmovsd  (%rax,%r10,8), %xmm0        /* c                  */
    vaddsd  %xmm0, %xmm0, %xmm1         /* 2c                 */

    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rbx,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm4         /* c + 0.125*d_i      */

    vmovsd  (%r13,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r12,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4         /*  + 0.125*d_j       */

    vmovsd  8(%rax,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  -8(%rax,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4         /*  + 0.125*d_k       */

    vmovsd  %xmm4, (%r14,%r10,8)

    inc     %r10
    jmp     .Lks
.Lks_done:

    inc     %r9
    cmp     (%rsp), %r9
    jl      .Lj

    inc     %r8
    cmp     (%rsp), %r8
    jl      .Li

    /* swap source and destination; repeat for the next half-step */
    xchg    %rdx, %rcx
    dec     %rdi
    jnz     .Lhalf

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    vzeroupper
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
