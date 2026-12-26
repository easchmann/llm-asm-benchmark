/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3-D heat stencil (Jacobi style):
 *   repeat tsteps times:
 *     for interior (i,j,k):
 *       B[i][j][k] = A[i][j][k]
 *                  + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
 *                  + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
 *                  + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
 *     for interior (i,j,k):
 *       A[i][j][k] = same expression with A and B swapped
 *
 * The two half-steps per time step are handled as one code body executed
 * 2*tsteps times, swapping the roles of A and B between halves.  The inner
 * k loop is vectorized with AVX (4 doubles per iteration); the remainder
 * (k mod 4) is done with VEX scalar instructions.  Operation order follows
 * the scalar reference exactly.
 *
 * All callee-saved registers (rbx, rbp, r12-r15) are preserved.  The plane
 * loop counter lives in its own register so the row/column counts (which
 * must stay n-2 for every plane) are never per-stencil somebody decremented.
 *
 * GNU assembler, AT&T syntax, x86-64 System V, no external calls.
 */
    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %r12             /* r12 = n                     */
    mov    %r12, %r13
    imul   %r12, %r13             /* r13 = n*n                   */
    mov    %rdx, %r14             /* r14 = A                     */
    mov    %rcx, %r15             /* r15 = B                     */
    mov    %rdi, %rbx
    add    %rdi, %rbx             /* rbx = 2*tsteps half-steps   */

.Lphase:
    mov    %r14, %rdi             /* src = A ... then B */
    mov    %r15, %rsi             /* dst = B ... then A */

    mov    %r12, %r8              /* r8  = n               */
    mov    %r12, %r10
    sub    $2, %r10               /* r10 = nc = n-2        */
    mov    %r10, %rbp             /* rbp = plane counter   */

    /* rolling pointers start at element (1,1,1) */
    lea    (%rdi, %r13, 8), %rax  /* src + 8*n*n bytes     */
    lea    8(%rax, %r8, 8), %rdx  /* rdx = src (1,1,1)     */
    lea    (%rsi, %r13, 8), %rax
    lea    8(%rax, %r8, 8), %r11  /* r11 = dst (1,1,1)     */

    mov    %r13, %rdi
    shl    $3, %rdi
    neg    %rdi                   /* rdi = -8*n*n (plane i-1) */
    mov    %r12, %rsi
    shl    $3, %rsi
    neg    %rsi                   /* rsi = -8*n   (row j-1)    */

    /* constants: ymm15 = 2.0, ymm14 = 0.125 */
    movabs $0x4000000000000000, %rax
    vmovq  %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    movabs $0x3FC0000000000000, %rax
    vmovq  %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14

.Li_loop:                          /* planes i = 1 .. n-2 */
    mov    %r10, %rcx             /* rows j = 1 .. n-2       */
.Lj_loop:
    mov    %r10, %rax
    shr    $2, %rax               /* number of full 4-lane groups */
    jz     .Lno_vec
.Lv_loop:
    vmovupd (%rdx), %ymm0          /* c          */
    vmulpd  %ymm15, %ymm0, %ymm5   /* 2c         */

    vmovupd (%rdx, %r13, 8), %ymm1 /* A[i+1]     */
    vsubpd  %ymm5, %ymm1, %ymm1    /* A[i+1]-2c  */
    vaddpd  (%rdx, %rdi, 1), %ymm1, %ymm1 /* + A[i-1] */
    vmulpd  %ymm14, %ymm1, %ymm1   /* 0.125*...  */

    vmovupd (%rdx, %r8, 8), %ymm2  /* A[j+1]     */
    vsubpd  %ymm5, %ymm2, %ymm2
    vaddpd  (%rdx, %rsi, 1), %ymm2, %ymm2 /* + A[j-1] */
    vmulpd  %ymm14, %ymm2, %ymm2

    vmovupd 8(%rdx), %ymm3         /* A[k+1]     */
    vsubpd  %ymm5, %ymm3, %ymm3
    vaddpd  -8(%rdx), %ymm3, %ymm3 /* + A[k-1]   */
    vmulpd  %ymm14, %ymm3, %ymm3

    vaddpd  %ymm1, %ymm0, %ymm0    /* c + d1     */
    vaddpd  %ymm2, %ymm0, %ymm0    /* + d2       */
    vaddpd  %ymm3, %ymm0, %ymm0    /* + d3       */
    vmovupd %ymm0, (%r11)

    add    $32, %rdx
    add    $32, %r11
    dec    %rax
    jne    .Lv_loop
.Lno_vec:
    mov    %r10, %rax
    and    $3, %rax               /* element count of remainder */
    jz     .Lrow_end
.Ls_loop:
    vmovsd (%rdx), %xmm0           /* c          */
    vmulsd %xmm15, %xmm0, %xmm5    /* 2c         */

    vmovsd (%rdx, %r13, 8), %xmm1  /* A[i+1]     */
    vsubsd %xmm5, %xmm1, %xmm1
    vaddsd (%rdx, %rdi, 1), %xmm1, %xmm1 /* + A[i-1] */
    vmulsd %xmm14, %xmm1, %xmm1

    vmovsd (%rdx, %r8, 8), %xmm2   /* A[j+1]     */
    vsubsd %xmm5, %xmm2, %xmm2
    vaddsd (%rdx, %rsi, 1), %xmm2, %xmm2 /* + A[j-1] */
    vmulsd %xmm14, %xmm2, %xmm2

    vmovsd 8(%rdx), %xmm3          /* A[k+1]     */
    vsubsd %xmm5, %xmm3, %xmm3
    vaddsd -8(%rdx), %xmm3, %xmm3  /* + A[k-1]   */
    vmulsd %xmm14, %xmm3, %xmm3

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)

    add    $8, %rdx
    add    $8, %r11
    dec    %rax
    jne    .Ls_loop
.Lrow_end:
    /* each row advances the rolling pointers by 8*nc + 2 elements;
       8*nc was already consumed inside the loops, so add 2 elements */
    add    $16, %rdx
    add    $16, %r11
    dec    %rcx
    jne    .Lj_loop

    /* next plane: pointer must move forward by 2n+2 elements */
    lea    (%rdx, %r8, 8), %rdx   /* + n   */
    lea    16(%rdx, %r8, 8), %rdx /* + n+2 */
    lea    (%r11, %r8, 8), %r11
    lea    16(%r11, %r8, 8), %r11
    dec    %rbp                   /* plane counter, nc is untouched */
    jne    .Li_loop

    /* swap A and B roles for the second half of the time step */
    mov    %r14, %rax
    mov    %r15, %r14
    mov    %rax, %r15

    dec    %rbx
    jne    .Lphase

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size heat3d, .-heat3d
