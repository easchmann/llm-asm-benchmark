/* heat3d: 3D 7-point stencil, tsteps iterations, alternating A/B.
   GNU as (AT&T syntax), System V AMD64, Linux.
   Uses AVX (4-wide double) along the k axis with a scalar remainder loop. */

    .section .rodata
    .align 32
.Leighth:
    .double 0.125

    .text
    .globl heat3d
    .type   heat3d, @function

/* void heat3d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
   Callee-saved register usage:
     rbx = n, rbp = n*n, r12 = n-2 (interior count per dim)
     r13 = timestep loop counter, r14 = -n, r15 = -n*n (for
     "negative" scaled indices: [reg + r14*8] == reg - 8*n) */
heat3d:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, 16
    mov     [rsp], rdx              /* save A across kernel calls */
    mov     [rsp+8], rcx            /* save B across kernel calls */
    mov     rbx, rsi                /* n */
    mov     rbp, rsi
    imul    rbp, rsi                /* n2 = n*n */
    mov     r12, rsi
    sub     r12, 2                  /* m = n-2 */
    mov     r14, rsi
    neg     r14                     /* -n */
    mov     r15, rbp
    neg     r15                     /* -n2 */
    mov     r13, rdi                /* tsteps counter */

.Ltimestep:
    mov     rdi, [rsp]              /* src = A */
    mov     rsi, [rsp+8]            /* dst = B */
    call    .Lkernel
    mov     rdi, [rsp+8]            /* src = B */
    mov     rsi, [rsp]              /* dst = A */
    call    .Lkernel
    dec     r13
    jnz     .Ltimestep

    add     rsp, 16
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret
    .size   heat3d, .-heat3d

/* Internal kernel: dst[i][j][k] = stencil(src), interior only.
   rdi = src, rsi = dst. Clobbers only caller-saved registers.
   Preserves rbx, rbp, r12, r13, r14, r15. */
.Lkernel:
    /* point rdi/rsi at element (1,1,1) */
    lea     rax, [rbp + rbx + 1]    /* n2 + n + 1 */
    shl     rax, 3
    add     rdi, rax
    add     rsi, rax
    vbroadcastsd ymm7, [rip + .Leighth]
    mov     rcx, r12                /* i counter */
.Li:
    mov     rdx, r12                /* j counter */
.Lj:
    mov     r11, rdi                /* src center: (i,j,1) */
    mov     r8,  rsi                /* dst center */
    mov     r9,  r12
    shr     r9, 2                   /* full 4-wide vectors = m/4 */
    mov     r10, r12
    and     r10, 3                  /* scalar remainder = m%4 */
    test    r9, r9
    je      .Lscal

    /* vector loop: process k = kv*4+1 .. kv*4+4 */
.Lvec:
    vmovupd ymm0, [r11]             /* c */
    vaddpd  ymm2, ymm0, ymm0        /* 2c (exact) */
    /* i direction: term = 0.125*((A[i+1] - 2c) + A[i-1]) */
    vmovupd ymm3, [r11 + rbp*8]     /* A[i+1][j][k] */
    vsubpd  ymm3, ymm3, ymm2
    vaddpd  ymm3, ymm3, [r11 + r15*8]   /* + A[i-1][j][k] */
    vmulpd  ymm3, ymm3, ymm7
    vaddpd  ymm4, ymm0, ymm3        /* acc = c + term */
    /* j direction */
    vmovupd ymm3, [r11 + rbx*8]     /* A[i][j+1][k] */
    vsubpd  ymm3, ymm3, ymm2
    vaddpd  ymm3, ymm3, [r11 + r14*8]   /* + A[i][j-1][k] */
    vmulpd  ymm3, ymm3, ymm7
    vaddpd  ymm4, ymm4, ymm3
    /* k direction */
    vmovupd ymm3, [r11 + 8]         /* A[i][j][k+1] */
    vsubpd  ymm3, ymm3, ymm2
    vaddpd  ymm3, ymm3, [r11 - 8]   /* + A[i][j][k-1] */
    vmulpd  ymm3, ymm3, ymm7
    vaddpd  ymm4, ymm4, ymm3
    vmovupd [r8], ymm4
    add     r11, 32
    add     r8, 32
    dec     r9
    jnz     .Lvec

    /* scalar remainder loop (0..3 elements) */
.Lscal:
    test    r10, r10
    je      .Ljdone
.Lsl:
    vmovsd  xmm0, [r11]             /* c */
    vaddsd  xmm2, xmm0, xmm0        /* 2c */
    vmovsd  xmm3, [r11 + rbp*8]
    vsubsd  xmm3, xmm3, xmm2
    vaddsd  xmm3, xmm3, [r11 + r15*8]
    vmulsd  xmm3, xmm3, xmm7
    vaddsd  xmm4, xmm0, xmm3
    vmovsd  xmm3, [r11 + rbx*8]
    vsubsd  xmm3, xmm3, xmm2
    vaddsd  xmm3, xmm3, [r11 + r14*8]
    vmulsd  xmm3, xmm3, xmm7
    vaddsd  xmm4, xmm4, xmm3
    vmovsd  xmm3, [r11 + 8]
    vsubsd  xmm3, xmm3, xmm2
    vaddsd  xmm3, xmm3, [r11 - 8]
    vmulsd  xmm3, xmm3, xmm7
    vaddsd  xmm4, xmm4, xmm3
    vmovsd  [r8], xmm4
    add     r11, 8
    add     r8, 8
    dec     r10
    jnz     .Lsl

.Ljdone:
    /* advance to (i, j+1, 1) */
    lea     rdi, [rdi + rbx*8]
    lea     rsi, [rsi + rbx*8]
    dec     rdx
    jnz     .Lj
    /* advance to (i+1, 1, 1): revert m extra row steps (8*n*m),
       then step one full plane (8*n2); net = 8*n*(n - m) = 16*n */
    lea     rdi, [rdi + rbx*8]
    lea     rdi, [rdi + rbx*8]
    lea     rsi, [rsi + rbx*8]
    lea     rsi, [rsi + rbx*8]
    dec     rcx
    jnz     .Li
    ret
