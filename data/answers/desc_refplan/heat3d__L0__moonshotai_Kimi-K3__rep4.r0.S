/* void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Executed as 2*tsteps half-steps; rdx is the stencil source and rcx the
 * destination, swapped after every half-step (A->B, then B->A, ...).
 *
 * Persistent registers inside the half-step loops:
 *   rdi = half-steps remaining, rsi = n, rdx = src base, rcx = dst base
 *   r15 = 8*n*n (bytes per i-plane), r11 = 1 + ((n-2) & -4) (vec-k end)
 *   (%rsp) = n-1          r8 = i, r9 = j, r10 = k
 *   rax = src line (i,j), rbx = (i-1,j), rbp = (i+1,j),
 *   r12 = (i,j-1), r13 = (i,j+1), r14 = dst line (i,j)
 *   ymm15 = 0.125 broadcast
 */

    .text
    .p2align 4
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

    add     %rdi, %rdi              /* half-steps = 2*tsteps */

    mov     %rsi, %r15
    imul    %rsi, %r15              /* n*n */
    shl     $3, %r15                /* 8*n*n */

    lea     -2(%rsi), %rax
    and     $-4, %rax
    inc     %rax
    mov     %rax, %r11              /* r11 = 1 + ((n-2) & -4) */

    lea     -1(%rsi), %rax
    mov     %rax, (%rsp)            /* n-1 */

    vbroadcastsd .LC0(%rip), %ymm15

.Lhalfstep:
    mov     $1, %r8                 /* i = 1 */
.Li_loop:
    mov     $1, %r9                 /* j = 1 */
.Lj_loop:
    /* line pointers for (i,j) */
    imul    $8, %rsi, %r10          /* 8*n */
    imul    %r9, %r10               /* j*8*n */
    mov     %r15, %rax
    imul    %r8, %rax               /* i*8*n*n */
    add     %r10, %rax              /* offset of (i,j,0) */
    lea     (%rcx,%rax), %r14       /* dst line (i,j) */
    add     %rdx, %rax              /* src line (i,j) */
    mov     %rax, %rbx
    sub     %r15, %rbx              /* (i-1,j) */
    lea     (%rax,%r15), %rbp       /* (i+1,j) */
    imul    $8, %rsi, %r10          /* 8*n */
    mov     %rax, %r12
    sub     %r10, %r12              /* (i,j-1) */
    lea     (%rax,%r10), %r13       /* (i,j+1) */

    mov     $1, %r10                /* k = 1 */
.Lk_vec:
    cmp     %r11, %r10
    jge     .Lk_vec_done

    vmovupd (%rbp,%r10,8), %ymm0    /* (i+1,j,k) */
    vmovupd (%rax,%r10,8), %ymm1    /* c = (i,j,k) */
    vaddpd  %ymm1, %ymm1, %ymm2     /* 2c */
    vsubpd  %ymm2, %ymm0, %ymm0     /* (i+1) - 2c */
    vaddpd  (%rbx,%r10,8), %ymm0, %ymm0 /* + (i-1) : d_i */
    vmulpd  %ymm15, %ymm0, %ymm0    /* 0.125*d_i */

    vmovupd (%r13,%r10,8), %ymm3    /* (i,j+1,k) */
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3 /* d_j */
    vmulpd  %ymm15, %ymm3, %ymm3    /* 0.125*d_j */
    vaddpd  %ymm3, %ymm0, %ymm0

    vmovupd 8(%rax,%r10,8), %ymm3   /* (i,j,k+1) */
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  -8(%rax,%r10,8), %ymm3, %ymm3 /* d_k */
    vmulpd  %ymm15, %ymm3, %ymm3    /* 0.125*d_k */
    vaddpd  %ymm3, %ymm0, %ymm0

    vaddpd  %ymm1, %ymm0, %ymm0     /* + c */
    vmovupd %ymm0, (%r14,%r10,8)

    add     $4, %r10
    jmp     .Lk_vec
.Lk_vec_done:

.Lk_scalar:
    cmp     (%rsp), %r10            /* k < n-1 ? */
    jge     .Lk_scalar_done

    vmovsd  (%rbp,%r10,8), %xmm0
    vmovsd  (%rax,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm1, %xmm2
    vsubsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%rbx,%r10,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0

    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vmovsd  8(%rax,%r10,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  -8(%rax,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%r10,8)

    inc     %r10
    jmp     .Lk_scalar
.Lk_scalar_done:

    inc     %r9
    lea     -1(%rsi), %r10          /* n-1 */
    cmp     %r10, %r9
    jl      .Lj_loop

    inc     %r8
    cmp     %r10, %r8
    jl      .Li_loop

    xchg    %rdx, %rcx              /* source <-> destination */
    dec     %rdi
    jnz     .Lhalfstep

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
    .balign 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
