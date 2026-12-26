/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each full time step:
 *   1) compute B from A over interior points (1 <= i,j,k <= n-2)
 *   2) compute A from B over interior points (same stencil)
 *
 * X_out[i,j,k] = X_in[i,j,k] + 0.125 * (
 *      X_in[i+1,j,k] + X_in[i-1,j,k]
 *    + X_in[i,j+1,k] + X_in[i,j-1,k]
 *    + X_in[i,j,k+1] + X_in[i,j,k-1]
 *    - 6*X_in[i,j,k] )
 *
 * index(i,j,k) = (i*n + j)*n + k, doubles (8 bytes each).
 * Boundary elements are never modified.
 */

    .text
    .globl heat3d
    .type heat3d,@function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                /* 16-byte align (6 pushes + 8 = 56, +8 = 64 -> 16-aligned incl. return addr) */

    movq    %rdi, %r15               /* r15 = tsteps */
    movq    %rsi, %r12               /* r12 = n */
    movq    %rdx, %rbp               /* rbp = A */
    movq    %rcx, %rbx               /* rbx = B */

    cmpq    $3, %r12
    jl      .Lheat3d_done
    testq   %r15, %r15
    jle     .Lheat3d_done

.Lheat3d_tstep_loop:
    movq    %rbp, %rdi               /* src = A */
    movq    %rbx, %rsi               /* dst = B */
    movq    %r12, %rdx               /* n */
    call    heat3d_sweep

    movq    %rbx, %rdi               /* src = B */
    movq    %rbp, %rsi               /* dst = A */
    movq    %r12, %rdx               /* n */
    call    heat3d_sweep

    decq    %r15
    jg      .Lheat3d_tstep_loop

.Lheat3d_done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d

/* ---------------------------------------------------------------
 * heat3d_sweep(double *src, double *dst, long n)
 *   rdi = src, rsi = dst, rdx = n
 * Follows standard SysV convention so it can be called normally.
 * Performs one full stencil sweep over interior points.
 * --------------------------------------------------------------- */
    .type heat3d_sweep,@function
heat3d_sweep:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi                     /* align stack (7 pushes -> need 1 more for 16-byte align with return addr) */

    movq    %rdi, %r12                /* r12 = src */
    movq    %rsi, %r13                /* r13 = dst */
    movq    %rdx, %r14                /* r14 = n */

    movq    %r14, %r15
    imulq   %r14, %r15                /* r15 = n*n */

    movq    %r14, %rbx
    subq    $2, %rbx                  /* rbx = n-2 (inclusive upper bound for i,j,k) */

    movq    $1, %rbp                  /* rbp = i, starts at 1 */
.Lsw_i_loop:
    cmpq    %rbx, %rbp
    jg      .Lsw_done

    movq    $1, %r8                   /* r8 = j, starts at 1 */
.Lsw_j_loop:
    cmpq    %rbx, %r8
    jg      .Lsw_i_next

    /* elem_offset(i,j,0) = (i*n + j) * n */
    movq    %rbp, %rax
    imulq   %r14, %rax
    addq    %r8, %rax
    imulq   %r14, %rax

    leaq    (%r12,%rax,8), %r9        /* r9  = &src[i,j,0]   (indexed by k) */
    leaq    (%r13,%rax,8), %r10       /* r10 = &dst[i,j,0]   (indexed by k) */
    leaq    (%r9,%r14,8), %r11        /* r11 = &src[i,j+1,0] (indexed by k) */

    /* &src[i,j-1,0] = r9 - n*8 ; &src[i+1,j,0] = r9 + n*n*8 ; &src[i-1,j,0] = r9 - n*n*8 */
    /* We only have r9..r15,rax,rcx,rdx,rdi,rsi free as scratch within this function body
       besides the persistent i/j/n/n2/bound regs (rbp, r8, r14, r15, rbx).
       Available scratch now: rax, rcx, rdx, rdi, rsi, r9, r10, r11 are used/usable.
       Let's compute remaining three neighbor pointers into rcx, rdx, rsi: */
    movq    %r14, %rax
    negq    %rax
    leaq    (%r9,%rax,8), %rcx        /* rcx = &src[i,j-1,0] */

    leaq    (%r9,%r15,8), %rdx        /* rdx = &src[i+1,j,0] */

    movq    %r15, %rax
    negq    %rax
    leaq    (%r9,%rax,8), %rsi        /* rsi = &src[i-1,j,0] */

    /* Now pointers indexed by k (k from 1 to n-2):
         r9  = src[i,j,k]
         r10 = dst[i,j,k]
         r11 = src[i,j+1,k]
         rcx = src[i,j-1,k]
         rdx = src[i+1,j,k]
         rsi = src[i-1,j,k]
       Loop counter k: use rax (free now). */

    movq    $1, %rax                  /* k = 1 */
.Lsw_k_loop:
    cmpq    %rbx, %rax
    jg      .Lsw_k_done

    movsd   (%r9,%rax,8), %xmm0       /* center */
    movsd   (%r11,%rax,8), %xmm1      /* j+1 */
    addsd   (%rcx,%rax,8), %xmm1      /* + j-1 */
    addsd   (%rdx,%rax,8), %xmm1      /* + i+1 */
    addsd   (%rsi,%rax,8), %xmm1      /* + i-1 */

    /* k+1 and k-1 : offset by +-1 element from (r9,rax,8) */
    movsd   8(%r9,%rax,8), %xmm2      /* k+1 */
    addsd   -8(%r9,%rax,8), %xmm2     /* + k-1 */

    addsd   %xmm2, %xmm1              /* xmm1 = sum of 6 neighbors */

    /* xmm1 = sum_neighbors - 6*center ; then *0.125 ; then + center */
    movsd   %xmm0, %xmm3
    mulsd   .Lconst_six(%rip), %xmm3  /* 6*center */
    subsd   %xmm3, %xmm1              /* sum_neighbors - 6*center */
    mulsd   .Lconst_eighth(%rip), %xmm1  /* * 0.125 */
    addsd   %xmm0, %xmm1              /* + center */

    movsd   %xmm1, (%r10,%rax,8)

    incq    %rax
    jmp     .Lsw_k_loop

.Lsw_k_done:
    incq    %r8
    jmp     .Lsw_j_loop

.Lsw_i_next:
    incq    %rbp
    jmp     .Lsw_i_loop

.Lsw_done:
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d_sweep, .-heat3d_sweep

    .section .rodata
    .align 8
.Lconst_six:
    .double 6.0
.Lconst_eighth:
    .double 0.125
