/* jacobi2d: 5-point Jacobi stencil, GNU as (AT&T syntax), x86-64 Linux.
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * For each timestep:
 *   B[i*n+j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
 *                   + A[(i+1)*n+j] + A[(i-1)*n+j])   for 1<=i,j<=n-2
 *   A[i*n+j] = 0.2*(B[i*n+j] + B[i*n+j-1] + B[i*n+j+1]
 *                   + B[(i+1)*n+j] + B[(i-1)*n+j])
 * Border rows/columns are left untouched.
 *
 * Register usage (fixed up front):
 *   %rbx = n*8            row stride in bytes
 *   %rbp = (n-2)*8        byte offset of last interior column
 *   %r11 = tsteps countdown
 *   %xmm5(64-bit lane) = 0.2
 * Per half-step:
 *   %rax -> source row i-1, %r8 -> source row i, %r9 -> source row i+1
 *   %r10 -> destination row i, %rsi = interior row count, %rdi = byte offset j*8
 */

    .text
    .p2align 4
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbx
    pushq   %rbp

    movq    %rdi, %r11              /* timestep countdown        */
    movq    %rsi, %rbx
    shlq    $3, %rbx                /* rbx = 8*n bytes per row   */
    leaq    -2(%rsi), %rbp
    shlq    $3, %rbp                /* rbp = 8*(n-2)             */
    movabsq $0x3FC999999999999A, %rax   /* double 0.2          */
    movq    %rax, %xmm5

.Ltime:
    /* ---- half step 1: B = stencil(A) ---- */
    movq    %rdx, %rax              /* rax -> A row 0            */
    movq    %rax, %r8
    addq    %rbx, %r8               /* r8  -> A row 1            */
    leaq    (%r8,%rbx), %r9         /* r9  -> A row 2            */
    leaq    (%rcx,%rbx), %r10       /* r10 -> B row 1            */
    movq    %rbp, %rsi
    shrq    $3, %rsi                /* rsi = n-2 interior rows   */
.Lrow1:
    movq    $8, %rdi                /* rdi = byte offset of j (8*j) */
.Lcol1:
    cmpq    %rbp, %rdi
    ja      .Lendrow1
    movsd   (%rax,%rdi), %xmm0      /* up    = A[i-1][j]         */
    movsd   -8(%r8,%rdi), %xmm1     /* left  = A[i][j-1]         */
    movsd   (%r8,%rdi), %xmm2       /* center= A[i][j]           */
    movsd   8(%r8,%rdi), %xmm3      /* right = A[i][j+1]         */
    movsd   (%r9,%rdi), %xmm4       /* down  = A[i+1][j]         */
    addsd   %xmm1, %xmm2            /* center + left             */
    addsd   %xmm3, %xmm2            /* + right                   */
    addsd   %xmm4, %xmm2            /* + down                    */
    addsd   %xmm0, %xmm2            /* + up                      */
    mulsd   %xmm5, %xmm2            /* * 0.2                     */
    movsd   %xmm2, (%r10,%rdi)
    addq    $8, %rdi
    jmp     .Lcol1
.Lendrow1:
    addq    %rbx, %rax
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    decq    %rsi
    jnz     .Lrow1

    /* ---- half step 2: A = stencil(B) ---- */
    movq    %rcx, %rax              /* rax -> B row 0            */
    movq    %rax, %r8
    addq    %rbx, %r8               /* r8  -> B row 1            */
    leaq    (%r8,%rbx), %r9         /* r9  -> B row 2            */
    leaq    (%rdx,%rbx), %r10       /* r10 -> A row 1            */
    movq    %rbp, %rsi
    shrq    $3, %rsi
.Lrow2:
    movq    $8, %rdi
.Lcol2:
    cmpq    %rbp, %rdi
    ja      .Lendrow2
    movsd   (%rax,%rdi), %xmm0      /* up    = B[i-1][j]         */
    movsd   -8(%r8,%rdi), %xmm1     /* left  = B[i][j-1]         */
    movsd   (%r8,%rdi), %xmm2       /* center= B[i][j]           */
    movsd   8(%r8,%rdi), %xmm3      /* right = B[i][j+1]         */
    movsd   (%r9,%rdi), %xmm4       /* down  = B[i+1][j]         */
    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm0, %xmm2
    mulsd   %xmm5, %xmm2
    movsd   %xmm2, (%r10,%rdi)
    addq    $8, %rdi
    jmp     .Lcol2
.Lendrow2:
    addq    %rbx, %rax
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r10
    decq    %rsi
    jnz     .Lrow2

    decq    %r11
    jnz     .Ltime

    popq    %rbp
    popq    %rbx
    ret
    .size   jacobi2d, . - jacobi2d

    .section .note.GNU-stack,"",@progbits
