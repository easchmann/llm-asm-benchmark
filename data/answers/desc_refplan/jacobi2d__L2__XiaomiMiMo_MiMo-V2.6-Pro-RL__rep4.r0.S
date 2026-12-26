/* jacobi2d(tsteps, n, A, B)
 *
 * A and B are n x n row-major double matrices (element (i,j) at i*n + j).
 * A step is two half-steps:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * over the interior 1 <= i,j <= n-2; borders are never written.
 *
 * The implementation runs 2*tsteps half-steps.  Each half-step writes one
 * matrix from the other, source base in %rdx, destination base in %rcx, and
 * swaps the two bases after the half-step, so the last half-step (index
 * 2*tsteps-1, odd) writes A, as the C form does.
 *
 * Register map
 *   %rdi  remaining half-steps (2*tsteps)
 *   %rsi  n
 *   %rdx  source base        %rcx  destination base
 *   %rbx  source row i-1     %r10  source row i
 *   %r12  source row i+1     %r11  destination row i
 *   %r8   row index i (1 .. n-2)   %r9  column index j
 *   %rax  end of the vector part of a row, 1 + ((n-2) & -4)
 *   %ymm15  0.2 broadcast in all four lanes
 *
 * The vector part processes columns j = 1, 5, 9, ... in groups of four; the
 * largest such j satisfies j+3 <= n-2, so all reads stay inside the row
 * (the right neighbour load starts at column <= n-4) and no border element is
 * written.  The scalar part finishes columns n_vec .. n-2.  Both parts build
 * the sum in the same order: centre + left + right + row i+1 + row i-1.
 */

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

    .p2align 4
jacobi2d:
    pushq   %rbx
    pushq   %r12

    addq    %rdi, %rdi                  /* half-steps = 2 * tsteps */
    jz      .Ldone

    vbroadcastsd .Lconst02(%rip), %ymm15 /* ymm15 = [0.2,0.2,0.2,0.2] */

    .p2align 4
.Lhalfstep:
    movq    %rdx, %rbx                  /* source row i-1 (row 0)   */
    leaq    (%rdx,%rsi,8), %r10         /* source row i    (row 1)   */
    leaq    (%r10,%rsi,8), %r12         /* source row i+1  (row 2)   */
    leaq    (%rcx,%rsi,8), %r11         /* destination row i         */
    movq    $1, %r8                     /* i = 1                     */

    .p2align 4
.Lrow:
    leaq    -1(%rsi), %rax              /* n - 1 */
    cmpq    %rax, %r8                   /* i < n-1 ? */
    jge     .Lswap

    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    incq    %rax                        /* rax = 1 + ((n-2) & -4)   */

    movq    $1, %r9                     /* j = 1                    */
    cmpq    %rax, %r9
    jge     .Lscalbound

    .p2align 4
.Lvec:
    vmovupd  (%r10,%r9,8), %ymm0                 /* centre: row i, col j   */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0         /* + left:  row i, col j-1 */
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0          /* + right: row i, col j+1 */
    vaddpd   (%r12,%r9,8), %ymm0, %ymm0          /* + row i+1, col j        */
    vaddpd   (%rbx,%r9,8), %ymm0, %ymm0          /* + row i-1, col j        */
    vmulpd   %ymm15, %ymm0, %ymm0                /* * 0.2                   */
    vmovupd  %ymm0, (%r11,%r9,8)                 /* write row i, cols j..j+3 */
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lvec

.Lscalbound:
    leaq    -1(%rsi), %rax              /* scalar bound: n - 1      */

    .p2align 4
.Lscal:
    cmpq    %rax, %r9                   /* j < n-1 ? */
    jge     .Lnextrow

    vmovsd   (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd   (%r12,%r9,8), %xmm0, %xmm0
    vaddsd   (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd   %xmm15, %xmm0, %xmm0
    vmovsd   %xmm0, (%r11,%r9,8)
    incq    %r9
    jmp     .Lscal

.Lnextrow:
    leaq    (%rbx,%rsi,8), %rbx         /* all four row pointers + 8*n */
    leaq    (%r10,%rsi,8), %r10
    leaq    (%r12,%rsi,8), %r12
    leaq    (%r11,%rsi,8), %r11
    incq    %r8
    jmp     .Lrow

.Lswap:
    xchgq   %rdx, %rcx                  /* source <-> destination    */
    decq    %rdi
    jnz     .Lhalfstep

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 5
.Lconst02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
