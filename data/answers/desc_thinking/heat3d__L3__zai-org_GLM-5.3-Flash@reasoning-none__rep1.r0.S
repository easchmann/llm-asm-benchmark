/* ----------------------------------------------------------------------
 * heat3d -- 3D heat / diffusion stencil, two half steps per time step.
 *
 *     void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 (Linux):  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A and B are n x n x n arrays; element (i,j,k) is stored at index
 * (i*n + j)*n + k (k fastest).  For every time step:
 *
 *   1) for all 1 <= i,j,k <= n-2:
 *        B[i][j][k] = A[i][j][k]
 *            + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *            + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *            + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *
 *   2) the identical update from B back into A.
 *
 * Boundary elements are only ever read, never written.
 *
 * The k direction is processed with 256-bit AVX (4 doubles per op),
 * the vector tail (0..3 remaining points) in scalar SSE2, using the
 * same operation order as the scalar expression above.
 *
 * Register map (callee-saved registers are saved/restored):
 *   r12/r13 : current source / destination base pointers (swapped
 *             between the two half steps of every time step)
 *   r15     : n8 - 40, largest row byte offset of a full 4-lane block
 *   r14     : n8 - 16, largest row byte offset of an interior element
 *   rbx     : n2b = n*n*8, plane stride in bytes
 *   r11     : n8  = n*8,   row stride in bytes
 *   rbp     : i loop counter,  r10 : j loop counter
 *   0(%rsp) : remaining half-step counter,  8(%rsp) : nk = n - 2
 * ---------------------------------------------------------------------- */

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
        sub     $24, %rsp              /* two spill slots, keeps alignment */

        /* ---- derive the loop geometry from n ---- */
        lea     -2(%rsi), %rax         /* nk = n - 2 (interior size axis) */
        mov     %rax, 8(%rsp)
        mov     %rsi, %r11
        shl     $3, %r11               /* r11 = n8 = 8*n (row stride)     */
        mov     %rsi, %rbx
        imul    %rsi, %rbx
        shl     $3, %rbx               /* rbx = n2b = 8*n*n (plane stride)*/
        lea     -40(%r11), %r15        /* bound for full 4-wide k blocks  */
        lea     -16(%r11), %r14        /* bound for the last interior k   */
        mov     %rdx, %r12             /* first source  = A               */
        mov     %rcx, %r13             /* first dest    = B               */

        /* ---- number of half steps = 2 * tsteps ---- */
        lea     (%rdi,%rdi,1), %rax
        mov     %rax, (%rsp)
        test    %rax, %rax
        je      .Ldone

.Lhalfstep:
        /* ======== one pass: dst(%r13) <- f(src(%r12)) ======== */
        mov     $1, %ebp               /* i = 1 */
.Li_loop:
        mov     $1, %r10d              /* j = 1 */
.Lj_loop:
        /* base addresses of the six rows used by interior row (i,j);
         * all point at element k = 0 of their row                      */
        mov     %rbp, %rax             /* i */
        imul    %rbx, %rax             /* i*n2b */
        mov     %r10, %rcx             /* j */
        imul    %r11, %rcx             /* j*n8 */
        lea     (%rax,%rcx,1), %rdx    /* S = i*n2b + j*n8 */
        lea     (%r12,%rdx,1), %rsi    /* src row (i,j)      */
        lea     (%r13,%rdx,1), %rdi    /* dst row (i,j)      */
        mov     %rsi, %r8
        sub     %rbx, %r8              /* src row (i-1,j) */
        lea     (%rsi,%rbx,1), %r9     /* src row (i+1,j) */
        mov     %rsi, %rdx
        sub     %r11, %rdx             /* src row (i,j-1) */
        lea     (%rsi,%r11,1), %rcx    /* src row (i,j+1) */

        /* k loop, %rax = byte offset of k (starts at k = 1) */
        mov     $8, %rax
.Lkvec:                                /* ---- 4 doubles per iteration ---- */
        cmp     %r15, %rax             /* whole 4-lane block interior?    */
        jg      .Ltail
        vmovupd (%rsi,%rax,1),  %ymm0  /* src[i][j][k .. k+3]    (c)      */
        vmovupd (%r9,%rax,1),   %ymm1  /* src[i+1][j][k .. k+3]           */
        vmovupd (%r8,%rax,1),   %ymm2  /* src[i-1][j][k .. k+3]           */
        vmovupd (%rcx,%rax,1),  %ymm3  /* src[i][j+1][k .. k+3]           */
        vmovupd (%rdx,%rax,1),  %ymm4  /* src[i][j-1][k .. k+3]           */
        vmovupd 8(%rsi,%rax,1),  %ymm5 /* src[i][j][k+1 .. k+4]           */
        vmovupd -8(%rsi,%rax,1), %ymm6 /* src[i][j][k-1 .. k+2]           */
        vaddpd  %ymm0, %ymm0, %ymm7    /* 2*c                             */
        vsubpd  %ymm7, %ymm1, %ymm1    /* A[i+1] - 2c                     */
        vaddpd  %ymm2, %ymm1, %ymm1    /*         + A[i-1]                */
        vsubpd  %ymm7, %ymm3, %ymm3    /* A[j+1] - 2c                     */
        vaddpd  %ymm4, %ymm3, %ymm3    /*         + A[j-1]                */
        vsubpd  %ymm7, %ymm5, %ymm5    /* A[k+1] - 2c                     */
        vaddpd  %ymm6, %ymm5, %ymm5    /*         + A[k-1]                */
        vmulpd  .Lc125(%rip), %ymm1, %ymm1
        vmulpd  .Lc125(%rip), %ymm3, %ymm3
        vmulpd  .Lc125(%rip), %ymm5, %ymm5
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1    /*         + c                     */
        vmovupd %ymm1, (%rdi,%rax,1)
        add     $32, %rax
        jmp     .Lkvec

.Ltail:                                /* ---- 0..3 leftover points ---- */
        cmp     %r14, %rax             /* still an interior k?            */
        jg      .Lj_end
        movsd   (%rsi,%rax,1),   %xmm0 /* c */
        movsd   %xmm0, %xmm1
        addsd   %xmm0, %xmm1           /* 2c */
        movsd   (%r9,%rax,1),    %xmm2 /* A[i+1] */
        subsd   %xmm1, %xmm2
        addsd   (%r8,%rax,1),    %xmm2 /* + A[i-1] */
        mulsd   .Lc125(%rip), %xmm2
        movsd   (%rcx,%rax,1),   %xmm3 /* A[j+1] */
        subsd   %xmm1, %xmm3
        addsd   (%rdx,%rax,1),   %xmm3 /* + A[j-1] */
        mulsd   .Lc125(%rip), %xmm3
        movsd   8(%rsi,%rax,1),  %xmm4 /* A[k+1] */
        subsd   %xmm1, %xmm4
        addsd   -8(%rsi,%rax,1), %xmm4 /* + A[k-1] */
        mulsd   .Lc125(%rip), %xmm4
        addsd   %xmm3, %xmm2
        addsd   %xmm4, %xmm2
        addsd   %xmm0, %xmm2           /* + c */
        movsd   %xmm2, (%rdi,%rax,1)
        add     $8, %rax
        jmp     .Ltail

.Lj_end:
        inc     %r10
        cmp     8(%rsp), %r10
        jle     .Lj_loop
        inc     %rbp
        cmp     8(%rsp), %rbp
        jle     .Li_loop

.Lpass_done:
        xchg    %r12, %r13             /* swap source and destination     */
        decq    (%rsp)
        jnz     .Lhalfstep

.Ldone:
        vzeroupper
        add     $24, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   heat3d, .-heat3d

/* 0.125 broadcast vector for the multiplier instructions */
        .section .rodata
        .p2align 5
.Lc125:
        .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
