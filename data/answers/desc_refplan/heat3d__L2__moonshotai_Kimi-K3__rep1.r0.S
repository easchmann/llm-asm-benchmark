/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V: tsteps = rdi, n = rsi, A = rdx, B = rcx.
 *
 * Strategy: run 2*tsteps half-steps.  Each half-step computes
 *   dst = src + 0.125 * (D_i + D_j + D_k)(src)
 * on the interior 1 <= i, j, k <= n-2, then src/dst are swapped
 * (first A -> B, then B -> A, and so on).  Boundary elements are
 * never written.
 *
 * Register use inside the loops:
 *   rsi = n-1 (bound for i, j and scalar k)
 *   rdi = 8*n (bytes per j-line)
 *   r15 = 8*n*n (bytes per i-plane)
 *   r8 = i, r9 = j, r10 = k
 *   r11 = 1 + ((n-2) & -4)  (end of the vector part over k)
 *   rax = &src[i][j][0] (centre line)
 *   r14 = &dst[i][j][0]
 *   rbx = &src[i-1][j][0], rbp = &src[i+1][j][0]
 *   r12 = &src[i][j-1][0], r13 = &src[i][j+1][0]
 *   rdx = src base, rcx = dst base (swapped after each half-step)
 *   ymm15 = 0.125 broadcast; ymm0-ymm4 are temporaries
 *   half-step counter is kept at (%rsp)
 */

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    add  %rdi, %rdi             /* 2*tsteps half-steps total */
    push %rdi                   /* half-step counter at (%rsp) */

    mov  %rsi, %r15
    imul %rsi, %r15             /* n*n */
    shl  $3, %r15               /* r15 = 8*n*n */
    mov  %rsi, %rdi
    shl  $3, %rdi               /* rdi = 8*n */
    dec  %rsi                   /* rsi = n-1 */
    mov  %rsi, %r11
    dec  %r11                   /* n-2 */
    and  $-4, %r11
    inc  %r11                   /* r11 = 1 + ((n-2) & -4) */
    vbroadcastsd .LC0(%rip), %ymm15   /* 0.125 in all four lanes */

.Lhalf:                         /* ---- one half-step ---- */
    mov  $1, %r8                /* i = 1 */
.Li_loop:
    cmp  %rsi, %r8
    jge  .Li_done               /* i >= n-1: plane loop finished */
    mov  $1, %r9                /* j = 1 */
.Lj_loop:
    cmp  %rsi, %r9
    jge  .Lj_done               /* j >= n-1: line loop finished */

    /* offset of element (i, j, 0) in bytes: i*8*n*n + j*8*n */
    mov  %r8, %rax
    imul %r15, %rax
    mov  %r9, %r14
    imul %rdi, %r14
    add  %rax, %r14             /* offset */
    mov  %r14, %rax
    add  %rdx, %rax             /* rax = src line (i,j,0) */
    add  %rcx, %r14             /* r14 = dst line (i,j,0) */
    mov  %rax, %rbx
    sub  %r15, %rbx             /* rbx = line (i-1,j,0) */
    mov  %rax, %rbp
    add  %r15, %rbp             /* rbp = line (i+1,j,0) */
    mov  %rax, %r12
    sub  %rdi, %r12             /* r12 = line (i,j-1,0) */
    mov  %rax, %r13
    add  %rdi, %r13             /* r13 = line (i,j+1,0) */

    mov  $1, %r10               /* k = 1 */
    cmp  %r11, %r10
    jge  .Lk_scalar             /* no vector part when n-2 < 4 */

    /* vector part: four k values per iteration */
.Lk_vec_loop:
    vmovupd (%rax,%r10,8), %ymm0        /* c  = centre */
    vaddpd  %ymm0, %ymm0, %ymm1         /* cc = c + c */
    vmovupd (%rbp,%r10,8), %ymm2        /* i+1 */
    vsubpd  %ymm1, %ymm2, %ymm2         /* i+1 - cc */
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2 /* d_i = ... + i-1 */
    vmovupd (%r13,%r10,8), %ymm3        /* j+1 */
    vsubpd  %ymm1, %ymm3, %ymm3         /* j+1 - cc */
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3 /* d_j = ... + j-1 */
    vmovupd 8(%rax,%r10,8), %ymm4       /* k+1 */
    vsubpd  %ymm1, %ymm4, %ymm4         /* k+1 - cc */
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4 /* d_k = ... + k-1 */
    vaddpd  %ymm3, %ymm2, %ymm2         /* d_i + d_j */
    vaddpd  %ymm4, %ymm2, %ymm2         /* (d_i + d_j) + d_k */
    vmulpd  %ymm15, %ymm2, %ymm2        /* * 0.125 */
    vaddpd  %ymm0, %ymm2, %ymm2         /* + c */
    vmovupd %ymm2, (%r14,%r10,8)        /* store dst k .. k+3 */
    add  $4, %r10
    cmp  %r11, %r10
    jl   .Lk_vec_loop

    /* scalar part: remaining k values, k < n-1 */
.Lk_scalar:
    cmp  %rsi, %r10
    jge  .Lk_done
.Lk_scalar_loop:
    vmovsd (%rax,%r10,8), %xmm0         /* c */
    vaddsd  %xmm0, %xmm0, %xmm1         /* cc = c + c */
    vmovsd  (%rbp,%r10,8), %xmm2        /* i+1 */
    vsubsd  %xmm1, %xmm2, %xmm2         /* i+1 - cc */
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2 /* d_i */
    vmovsd  (%r13,%r10,8), %xmm3        /* j+1 */
    vsubsd  %xmm1, %xmm3, %xmm3         /* j+1 - cc */
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3 /* d_j */
    vmovsd  8(%rax,%r10,8), %xmm4       /* k+1 */
    vsubsd  %xmm1, %xmm4, %xmm4         /* k+1 - cc */
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4 /* d_k */
    vaddsd  %xmm3, %xmm2, %xmm2         /* d_i + d_j */
    vaddsd  %xmm4, %xmm2, %xmm2         /* + d_k */
    vmulsd  %xmm15, %xmm2, %xmm2        /* * 0.125 */
    vaddsd  %xmm0, %xmm2, %xmm2         /* + c */
    vmovsd  %xmm2, (%r14,%r10,8)
    inc  %r10
    cmp  %rsi, %r10
    jl   .Lk_scalar_loop
.Lk_done:

    inc  %r9
    jmp  .Lj_loop
.Lj_done:
    inc  %r8
    jmp  .Li_loop
.Li_done:

    /* swap src and dst, then count down the half-steps */
    mov  %rdx, %rax
    mov  %rcx, %rdx
    mov  %rax, %rcx
    decq (%rsp)
    jnz  .Lhalf

    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    vzeroupper
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
