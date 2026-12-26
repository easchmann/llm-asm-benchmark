/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 *   repeat tsteps times:
 *       B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *       A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *   for 1 <= i,j <= n-2, matrices are n x n row-major.
 *
 * System V AMD64 ABI: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Register allocation:
 *   rdi : remaining pass counter (2*tsteps)
 *   rsi : n
 *   rdx/rcx : A / B bases (fixed)
 *   r8  : row stride = 8*n
 *   r9  : current source base
 *   r10 : current destination base
 *   r11 : vector iterations per row = (n-2) >> 2
 *   r12 : source row pointer, row i
 *   r13 : source row pointer, row i-1
 *   r14 : source row pointer, row i+1
 *   r15 : destination row pointer, row i
 *   rbx : column byte offset inside the row (starts at 8 = column 1)
 *   rbp : interior row counter (n-2)
 *   ymm15 : broadcast constant 0.2
 *   rax, xmm/ymm 0-4 : scratch
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        /* guards: nothing to do if n < 3 or tsteps < 1 */
        cmp     $3, %rsi
        jl      .Lreturn
        cmp     $1, %rdi
        jl      .Lreturn

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        lea     0(,%rsi,8), %r8         /* r8 = stride = 8*n            */
        mov     %rdx, %r9               /* r9  = source  base = A       */
        mov     %rcx, %r10              /* r10 = dest    base = B       */
        add     %rdi, %rdi              /* rdi = total passes = 2*tsteps */
        mov     %rsi, %r11
        sub     $2, %r11
        shr     $2, %r11                /* vectors per row = (n-2)>>2   */

        vbroadcastsd .Lpoint_two(%rip), %ymm15

        /* ---------------- one pass: read r9, write r10 ---------------- */
.Lpass:
        mov     %rsi, %rbp
        sub     $2, %rbp                /* inner rows = n-2             */
        mov     %r9,   %r13             /* src[i-1] for i = 1           */
        lea     (%r9,%r8),  %r12        /* src[i]                       */
        lea     (%r12,%r8), %r14        /* src[i+1]                     */
        lea     (%r10,%r8), %r15        /* dst[i]                       */

.Lrow:
        mov     $8, %rbx                /* byte offset of column j = 1  */
        mov     %r11, %rax
        test    %rax, %rax
        jle     .Ltail_scalar

        .p2align 4
.Lvec:
        vmovupd         (%r12,%rbx),    %ymm0   /* src[i][j]     */
        vmovupd        -8(%r12,%rbx),   %ymm1   /* src[i][j-1]   */
        vmovupd         8(%r12,%rbx),   %ymm2   /* src[i][j+1]   */
        vmovupd         (%r14,%rbx),    %ymm3   /* src[i+1][j]   */
        vmovupd         (%r13,%rbx),    %ymm4   /* src[i-1][j]   */
        vaddpd          %ymm1, %ymm0, %ymm0     /* + j-1         */
        vaddpd          %ymm2, %ymm0, %ymm0     /* + j+1         */
        vaddpd          %ymm3, %ymm0, %ymm0     /* + i+1         */
        vaddpd          %ymm4, %ymm0, %ymm0     /* + i-1         */
        vmulpd          %ymm15, %ymm0, %ymm0    /* * 0.2         */
        vmovupd         %ymm0, (%r15,%rbx)      /* dst[i][j..j+1] */
        add     $32, %rbx
        dec     %rax
        jnz     .Lvec

.Ltail_scalar:
        mov     %rsi, %rax
        sub     $2, %rax
        and     $3, %rax                /* tail elements = (n-2) & 3    */
        test    %rax, %rax
        jle     .Lrow_next

        .p2align 4
.Lsca:
        vmovsd          (%r12,%rbx),    %xmm0   /* src[i][j]     */
        vaddsd         -8(%r12,%rbx),   %xmm0, %xmm0
        vaddsd          8(%r12,%rbx),   %xmm0, %xmm0
        vaddsd          (%r14,%rbx),    %xmm0, %xmm0
        vaddsd          (%r13,%rbx),    %xmm0, %xmm0
        vmulsd          %xmm15, %xmm0, %xmm0    /* * 0.2         */
        vmovsd          %xmm0, (%r15,%rbx)
        add     $8, %rbx
        dec     %rax
        jnz     .Lsca

.Lrow_next:
        add     %r8, %r13
        add     %r8, %r12
        add     %r8, %r14
        add     %r8, %r15
        dec     %rbp
        jnz     .Lrow

        /* swap source and destination for the next pass */
        mov     %r9,  %rax
        mov     %r10, %r9
        mov     %rax, %r10

        dec     %rdi
        jnz     .Lpass

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
.Lreturn:
        ret
        .size   jacobi2d, .-jacobi2d

        .section        .rodata
        .p2align 5
.Lpoint_two:
        .double 0.2
