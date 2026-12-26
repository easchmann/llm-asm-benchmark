/* jacobi2d - 5-point Jacobi stencil, two half-steps per time iteration.
   void jacobi2d(long tsteps, long n, double *A, double *B)
   A, B are n x n row-major matrices, A != B, n >= 3, tsteps >= 1.
   GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (no AVX-512).
*/
    .text

    .globl  jacobi2d
    .type   jacobi2d, @function
    .align  16
jacobi2d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* r15 = tsteps, r12 = n, r13 = A, r14 = B,
       r10 = row stride in bytes (8*n),
       r9 / r11 / r8 = source rows i-1 / i / i+1,
       rbp = destination row i, rbx = i, rcx = j, rsi = n-2,
       ymm5 = broadcast 0.2, xmm6 = scalar 0.2,
       rax, rdx, rdi = scratch. */
    mov    %rdi, %r15
    mov    %rsi, %r12
    mov    %rdx, %r13
    mov    %rcx, %r14
    lea    (,%r12,8), %r10            /* r10 = 8*n bytes per row */

    vmovupd .Lconst02(%rip), %ymm5    /* ymm5 = {0.2,0.2,0.2,0.2} */
    vmovsd  .Lconst02(%rip), %xmm6    /* xmm6 = 0.2 */

.Ltime_loop:
    /* ------- half-step 1: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]
                                 +A[i-1][j]+A[i+1][j]) ------- */
    mov    %r13, %r9                  /* source rows: A              */
    lea    (%r13,%r10), %r11
    lea    (%r13,%r10,2), %r8
    lea    (%r14,%r10), %rbp          /* destination rows: B         */
    mov    $1, %ebx                   /* i = 1                       */
.Lrow1:
    lea    -2(%r12), %rsi             /* rsi = n-2                   */
    mov    $1, %ecx                   /* j = 1                       */
.Lvec1:
    lea    3(%rcx), %rax
    cmp    %rsi, %rax                 /* j+3 > n-2 ? -> scalar tail  */
    ja     .Ltail1
    /* vector block: j, j+1, j+2, j+3 */
    lea    (%r11,%rcx,8), %rax        /* &A[i][j]   */
    lea    (%r9,%rcx,8),  %rdx        /* &A[i-1][j] */
    lea    (%r8,%rcx,8),  %rdi        /* &A[i+1][j] */
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1           /* left neighbours  */
    vmovupd 8(%rax), %ymm2            /* right neighbours */
    vmovupd (%rdx), %ymm3             /* up neighbour     */
    vmovupd (%rdi), %ymm4             /* down neighbour   */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rcx,8)
    add    $4, %rcx
    jmp    .Lvec1
.Ltail1:
    cmp    %rsi, %rcx                 /* j > n-2 ? -> row done       */
    ja     .Lrowdone1
    /* scalar remainder */
    lea    (%r11,%rcx,8), %rax
    lea    (%r9,%rcx,8),  %rdx
    lea    (%r8,%rcx,8),  %rdi
    vmovsd (%rax), %xmm0              /* A[i][j]   */
    vaddsd -8(%rax), %xmm0, %xmm0     /* A[i][j-1] */
    vaddsd 8(%rax), %xmm0, %xmm0      /* A[i][j+1] */
    vaddsd (%rdx), %xmm0, %xmm0       /* A[i-1][j] */
    vaddsd (%rdi), %xmm0, %xmm0       /* A[i+1][j] */
    vmulsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rcx,8)
    inc    %rcx
    jmp    .Ltail1
.Lrowdone1:
    add    %r10, %r9
    add    %r10, %r11
    add    %r10, %r8
    add    %r10, %rbp
    inc    %rbx
    lea    -1(%r12), %rax             /* n-1                         */
    cmp    %rax, %rbx                 /* i < n-1 ?                   */
    jb     .Lrow1

    /* ------- half-step 2: A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]
                                 +B[i-1][j]+B[i+1][j]) ------- */
    mov    %r14, %r9                  /* source rows: B              */
    lea    (%r14,%r10), %r11
    lea    (%r14,%r10,2), %r8
    lea    (%r13,%r10), %rbp          /* destination rows: A         */
    mov    $1, %ebx                   /* i = 1                       */
.Lrow2:
    lea    -2(%r12), %rsi             /* rsi = n-2                   */
    mov    $1, %ecx                   /* j = 1                       */
.Lvec2:
    lea    3(%rcx), %rax
    cmp    %rsi, %rax                 /* j+3 > n-2 ? -> scalar tail  */
    ja     .Ltail2
    /* vector block: j, j+1, j+2, j+3 */
    lea    (%r11,%rcx,8), %rax        /* &B[i][j]   */
    lea    (%r9,%rcx,8),  %rdx        /* &B[i-1][j] */
    lea    (%r8,%rcx,8),  %rdi        /* &B[i+1][j] */
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1           /* left neighbours  */
    vmovupd 8(%rax), %ymm2            /* right neighbours */
    vmovupd (%rdx), %ymm3             /* up neighbour     */
    vmovupd (%rdi), %ymm4             /* down neighbour   */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rcx,8)
    add    $4, %rcx
    jmp    .Lvec2
.Ltail2:
    cmp    %rsi, %rcx                 /* j > n-2 ? -> row done       */
    ja     .Lrowdone2
    /* scalar remainder */
    lea    (%r11,%rcx,8), %rax
    lea    (%r9,%rcx,8),  %rdx
    lea    (%r8,%rcx,8),  %rdi
    vmovsd (%rax), %xmm0              /* B[i][j]   */
    vaddsd -8(%rax), %xmm0, %xmm0     /* B[i][j-1] */
    vaddsd 8(%rax), %xmm0, %xmm0      /* B[i][j+1] */
    vaddsd (%rdx), %xmm0, %xmm0       /* B[i-1][j] */
    vaddsd (%rdi), %xmm0, %xmm0       /* B[i+1][j] */
    vmulsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%rcx,8)
    inc    %rcx
    jmp    .Ltail2
.Lrowdone2:
    add    %r10, %r9
    add    %r10, %r11
    add    %r10, %r8
    add    %r10, %rbp
    inc    %rbx
    lea    -1(%r12), %rax             /* n-1                         */
    cmp    %rax, %rbx                 /* i < n-1 ?                   */
    jb     .Lrow2

    dec    %r15
    jnz    .Ltime_loop

    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    /* .size must appear while still in .text so that ".-jacobi2d"
       evaluates to a constant. */
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 32
.Lconst02:
    .double 0.2, 0.2, 0.2, 0.2
