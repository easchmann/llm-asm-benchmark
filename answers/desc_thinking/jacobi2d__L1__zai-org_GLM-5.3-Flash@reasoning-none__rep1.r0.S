/* call-id: 672119 */

/* -------------------------------------------------------------------
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * Row-major n x n double arrays.  Per time step:
 *   for 1 <= i,j <= n-2:
 *     B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   for 1 <= i,j <= n-2:
 *     A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 * Border rows/columns are read but never written.  A and B do not
 * overlap, so a half sweep only reads SRC and only writes DST.
 *
 * Vectorization: 4 doubles per ymm register, unaligned accesses.
 * Full 4-lane vectors across the row first, scalar tail afterwards.
 * The len-5 sums are evaluated in the same order as the C source:
 * (((center + left) + right) + south) + north, times 0.2.
 * ------------------------------------------------------------------- */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function

        .section .rodata
        .p2align 3
.Ltwo_tenths:
        .double 0.2

        .text

/* HALF SRC, DST : one half sweep.
 * Expected setup before each sweep:
 *   %r9  = ((n-2) & ~3) * 8   bytes per row handled by full vectors
 *   %r10 = n-2                interior points per row / rows per sweep
 *   %r11 = 8*n                row stride in bytes
 *   %ymm5 = 0.2 broadcast     %xmm6 = 0.2
 * Uses/clobbers in the sweep: %r8 %r13 %r14 %rax %rcx %rdx %rsi,
 * %xmm0 and %ymm0-%ymm4. */
.macro  HALF SRC, DST
        lea     (\SRC,%r11), %r13       /* %r13 = cur: &SRC[1][0]        */
        lea     (\DST,%r11), %r14       /* %r14 = out: &DST[1][0]        */
        mov     %r10, %r8               /* interior rows to process      */
        mov     %r10, %rdx
        shl     $3, %rdx                /* tail byte bound = (n-2)*8     */
.Lrow_\@:
        mov     %r13, %rax
        sub     %r11, %rax              /* %rax = row i-1 (may be border)*/
        mov     %r13, %rsi
        add     %r11, %rsi              /* %rsi = row i+1 (may be border)*/
        xor     %ecx, %ecx              /* %rcx = byte offset of column  */
        cmp     %r9, %rcx
        jae     .Ltail_\@
.Lvec_\@:
        vmovupd (%r13,%rcx), %ymm0      /* left   : SRC[i  ][j-1 .. j+2] */
        vmovupd 8(%rax,%rcx), %ymm1     /* north  : SRC[i-1][j   .. j+3] */
        vmovupd 8(%rsi,%rcx), %ymm2     /* south  : SRC[i+1][j   .. j+3] */
        vmovupd 16(%r13,%rcx), %ymm3    /* right  : SRC[i  ][j+1 .. j+4] */
        vmovupd 8(%r13,%rcx), %ymm4     /* center : SRC[i  ][j   .. j+3] */
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, 8(%r14,%rcx)     /* DST[i][j .. j+3]              */
        add     $32, %rcx
        cmp     %r9, %rcx
        jb      .Lvec_\@
.Ltail_\@:
        cmp     %rdx, %rcx
        jae     .Lnextrow_\@
.Lst_\@:
        vmovsd  8(%r13,%rcx), %xmm0     /* center */
        vaddsd  (%r13,%rcx), %xmm0, %xmm0    /* + left   */
        vaddsd  16(%r13,%rcx), %xmm0, %xmm0  /* + right  */
        vaddsd  8(%rsi,%rcx), %xmm0, %xmm0   /* + south  */
        vaddsd  8(%rax,%rcx), %xmm0, %xmm0   /* + north  */
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%r14,%rcx)
        add     $8, %rcx
        cmp     %rdx, %rcx
        jb      .Lst_\@
.Lnextrow_\@:
        add     %r11, %r13
        add     %r11, %r14
        dec     %r8
        jnz     .Lrow_\@
.endm

        .text
        .p2align 4
jacobi2d:
        endbr64
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14

        /* args: %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
        mov     %rdi, %rbx
        test    %rbx, %rbx
        jle     .Ldone                  /* tsteps <= 0 : nothing to do   */
        mov     %rsi, %r11
        shl     $3, %r11                /* %r11 = 8*n row stride         */
        lea     -2(%rsi), %r10          /* %r10 = n-2 interior count     */
        cmp     $1, %r10
        jl      .Ldone                  /* no interior points at all     */
        mov     %rdx, %rbp              /* %rbp = A                      */
        mov     %rcx, %r12              /* %r12 = B                      */
        mov     %r10, %r9
        and     $-4, %r9                /* full 4-lane vectors per row   */
        shl     $3, %r9                 /* %r9 = vector bytes per row    */
        vbroadcastsd .Ltwo_tenths(%rip), %ymm5
        vmovsd  .Ltwo_tenths(%rip), %xmm6

.Louter:
        HALF    %rbp, %r12              /* B[i][j] <- stencil of A       */
        HALF    %r12, %rbp              /* A[i][j] <- stencil of B       */
        dec     %rbx
        jnz     .Louter

.Ldone:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
.size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
