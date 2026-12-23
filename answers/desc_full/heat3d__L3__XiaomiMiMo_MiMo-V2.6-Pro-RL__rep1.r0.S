/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n x n arrays, element (i,j,k) at (i*n + j)*n + k (k fastest).
 * Every timestep runs two sweeps over the interior (1 <= i,j,k <= n-2):
 *
 *    dst[i][j][k] = src[i][j][k]
 *                 + 0.125 * (  (src[i-1][j][k] - 2*c + src[i+1][j][k])
 *                            + (src[i][j-1][k] - 2*c + src[i][j+1][k])
 *                            + (src[i][j][k-1] - 2*c + src[i][j][k+1]) ),
 *    c = src[i][j][k]
 *
 * Boundary elements of both arrays are left untouched.
 *
 * Registers
 *   r15  2*tsteps                    rbx  8*n*n  (plane stride)
 *   r14  n-2                         rbp   8*n   (row stride)
 *   r13  current src base            r8   -8*n
 *   r12  current dst base            r9   -8*n*n
 *   rdx  i counter                   r11   vector bytes per row
 *   r10  j counter                   rdi   vector end, rsi scalar end
 *   rax  current src pointer (k)     rcx   current dst pointer (k)
 *
 * System V AMD64 only: no calls, callee-saved regs preserved.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        leaq    (%rdi,%rdi), %r15          /* r15 = 2*tsteps (sweep count)   */
        leaq    -2(%rsi), %r14             /* r14 = n-2                      */
        movq    %rdx, %r13                 /* r13 = src = A                  */
        movq    %rcx, %r12                 /* r12 = dst = B                  */

        movq    %rsi, %rbp
        shlq    $3, %rbp                   /* rbp = 8*n      (row stride)    */
        movq    %rsi, %rbx
        imulq   %rsi, %rbx
        shlq    $3, %rbx                   /* rbx = 8*n*n    (plane stride)  */

        movq    %rbp, %r8
        negq    %r8                        /* r8  = -8*n                     */
        movq    %rbx, %r9
        negq    %r9                        /* r9  = -8*n*n                   */

        leaq    -16(%rbp), %r11            /* 8*(n-2) : byte span of interior*/
        andq    $-32, %r11                 /* r11 = vectorised span          */

        vbroadcastsd .LC0(%rip), %ymm13    /* ymm13 = 0.125                  */
        vbroadcastsd .LC1(%rip), %ymm12    /* ymm12 = 6.0                    */

        /* ---- sweep loop ------------------------------------------------ */
        .p2align 4
sweep_loop:
        /* rax/rcx -> element (1,1,1) of src / dst */
        leaq    8(%r13,%rbx,1), %rax
        addq    %rbp, %rax
        leaq    8(%r12,%rbx,1), %rcx
        addq    %rbp, %rcx

        movq    %r14, %rdx                 /* i counter = n-2                */

        /* ---- i loop ---------------------------------------------------- */
        .p2align 4
i_loop:
        movq    %r14, %r10                 /* j counter = n-2                */

        /* ---- j loop (one row of k) ------------------------------------ */
        .p2align 4
j_loop:
        leaq    (%rax,%r11,1), %rdi        /* rdi = vector end (exclusive)   */
        leaq    -16(%rax,%rbp,1), %rsi     /* rsi = scalar end (k = n-1)     */

        cmpq    %rdi, %rax
        jae     scalar_part

        /* ---- vector part: 4 doubles per iteration ---------------------- */
        .p2align 4
vec_loop:
        vmovupd (%rax), %ymm0              /* cur[k .. k+3]                  */
        vmovupd -8(%rax), %ymm1            /* cur[k-1 .. k+2]                */
        vmovupd 8(%rax), %ymm2             /* cur[k+1 .. k+4]                */
        vaddpd  %ymm2, %ymm1, %ymm1        /* -> + neighbour along z         */
        vmovupd (%rax,%r8,1), %ymm2        /* src[i][j-1][k]                 */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rax,%rbp,1), %ymm2       /* src[i][j+1][k]                 */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rax,%r9,1), %ymm2        /* src[i-1][j][k]                 */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%rax,%rbx,1), %ymm2       /* src[i+1][j][k]                 */
        vaddpd  %ymm2, %ymm1, %ymm1        /* sum of 6 neighbours            */
        vmulpd  %ymm12, %ymm0, %ymm2       /* 6.0 * cur                      */
        vsubpd  %ymm2, %ymm1, %ymm1        /* sum - 6*cur                    */
        vmulpd  %ymm13, %ymm1, %ymm1       /* 0.125 * (...)                  */
        vaddpd  %ymm1, %ymm0, %ymm0        /* cur + 0.125*(...)              */
        vmovupd %ymm0, (%rcx)              /* store                          */
        addq    $32, %rax
        addq    $32, %rcx
        cmpq    %rdi, %rax
        jb      vec_loop

        /* ---- scalar tail ---------------------------------------------- */
        .p2align 4
scalar_part:
        cmpq    %rsi, %rax
        jae     row_done

        .p2align 4
scalar_loop:
        vmovsd  (%rax), %xmm0              /* cur[k]                         */
        vmovsd  -8(%rax), %xmm1            /* cur[k-1]                       */
        vmovsd  8(%rax), %xmm2             /* cur[k+1]                       */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%rax,%r8,1), %xmm2        /* [i][j-1][k]                    */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%rax,%rbp,1), %xmm2       /* [i][j+1][k]                    */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%rax,%r9,1), %xmm2        /* [i-1][j][k]                    */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%rax,%rbx,1), %xmm2       /* [i+1][j][k]                    */
        vaddsd  %xmm2, %xmm1, %xmm1        /* sum of 6 neighbours            */
        vmulsd  %xmm12, %xmm0, %xmm2       /* 6.0 * cur                      */
        vsubsd  %xmm2, %xmm1, %xmm1
        vmulsd  %xmm13, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        cmpq    %rsi, %rax
        jb      scalar_loop

        /* ---- next j (next row of the same plane) ----------------------- */
row_done:
        addq    $16, %rax                  /* -> (i, j+1, 1)                 */
        addq    $16, %rcx
        decq    %r10
        jnz     j_loop

        /* ---- next i (next plane) -------------------------------------- */
        leaq    (%rax,%rbp,2), %rax        /* + 2*rows -> (i+1, 1, 1)        */
        leaq    (%rcx,%rbp,2), %rcx
        decq    %rdx
        jnz     i_loop

        /* ---- next sweep: swap source and destination ------------------ */
        xchgq   %r12, %r13
        decq    %r15
        jnz     sweep_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 3
.LC0:   .double 0.125
.LC1:   .double 6.0

        .section .note.GNU-stack,"",@progbits
