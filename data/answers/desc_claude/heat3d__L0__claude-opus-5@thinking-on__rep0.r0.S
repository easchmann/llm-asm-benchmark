/* heat3d: 3-D 7-point Jacobi-style heat stencil, AVX implementation
 *
 *   void heat3d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Register usage inside the kernel:
 *   rdi : remaining time steps
 *   rdx : A        rcx : B
 *   r8  : plane stride in bytes  (n*n*8)
 *   r9  : row   stride in bytes  (n*8)
 *   r15 : cnt = n-2              (interior extent in each dimension)
 *   r10 : i counter   r11 : j counter   r14 : k counter
 *   rax : &src(i,j,k)      rbx : &src(i-1,j,k)
 *   r12 : &src(i,j-1,k)    r13 : &dst(i,j,k)
 *   ymm14 : 0.125 broadcast    ymm15 : 2.0 broadcast
 *
 * The arithmetic is performed in exactly the same order as the reference C
 * code, so results are bit-identical.
 */

    .text

/* ---------------------------------------------------------------- */
/* one 4-wide (256-bit) stencil block at byte offset \off           */
/* ---------------------------------------------------------------- */
    .macro VBLOCK off, c, t, a, b, d
    vmovupd     \off(%rax), %\c                  /* center                */
    vmulpd      %ymm15, %\c, %\t                 /* 2.0 * center          */
    vmovupd     \off(%rbx,%r8,2), %\a            /* i+1                   */
    vsubpd      %\t, %\a, %\a
    vaddpd      \off(%rbx), %\a, %\a             /* + i-1                 */
    vmovupd     \off(%r12,%r9,2), %\b            /* j+1                   */
    vsubpd      %\t, %\b, %\b
    vaddpd      \off(%r12), %\b, %\b             /* + j-1                 */
    vmovupd     \off+8(%rax), %\d                /* k+1                   */
    vsubpd      %\t, %\d, %\d
    vaddpd      \off-8(%rax), %\d, %\d           /* + k-1                 */
    vmulpd      %ymm14, %\a, %\a
    vmulpd      %ymm14, %\b, %\b
    vmulpd      %ymm14, %\d, %\d
    vaddpd      %\b, %\a, %\a
    vaddpd      %\d, %\a, %\a
    vaddpd      %\c, %\a, %\a
    vmovupd     %\a, \off(%r13)
    .endm

/* ---------------------------------------------------------------- */
/* one scalar stencil element                                       */
/* ---------------------------------------------------------------- */
    .macro SBLOCK
    vmovsd      (%rax), %xmm0
    vmulsd      %xmm15, %xmm0, %xmm1
    vmovsd      (%rbx,%r8,2), %xmm2
    vsubsd      %xmm1, %xmm2, %xmm2
    vaddsd      (%rbx), %xmm2, %xmm2
    vmovsd      (%r12,%r9,2), %xmm3
    vsubsd      %xmm1, %xmm3, %xmm3
    vaddsd      (%r12), %xmm3, %xmm3
    vmovsd      8(%rax), %xmm4
    vsubsd      %xmm1, %xmm4, %xmm4
    vaddsd      -8(%rax), %xmm4, %xmm4
    vmulsd      %xmm14, %xmm2, %xmm2
    vmulsd      %xmm14, %xmm3, %xmm3
    vmulsd      %xmm14, %xmm4, %xmm4
    vaddsd      %xmm3, %xmm2, %xmm2
    vaddsd      %xmm4, %xmm2, %xmm2
    vaddsd      %xmm0, %xmm2, %xmm2
    vmovsd      %xmm2, (%r13)
    .endm

/* ---------------------------------------------------------------- */
/* full sweep:  dst(interior) = stencil(src)                        */
/*   \src, \dst are register names without '%' (e.g. rdx, rcx)      */
/*   \id is a unique label suffix                                   */
/* ---------------------------------------------------------------- */
    .macro KERNEL src, dst, id
    /* rax = src + plane + row + 8   ->  &src(1,1,1) */
    mov         %\src, %rax
    add         %r8, %rax
    add         %r9, %rax
    add         $8, %rax
    mov         %rax, %rbx
    sub         %r8, %rbx                        /* &src(0,1,1) */
    mov         %rax, %r12
    sub         %r9, %r12                        /* &src(1,0,1) */
    mov         %\dst, %r13
    add         %r8, %r13
    add         %r9, %r13
    add         $8, %r13                         /* &dst(1,1,1) */

    mov         %r15, %r10                       /* i = n-2 iterations */
    .align 16
.Li\id:
    mov         %r15, %r11                       /* j = n-2 iterations */
    .align 16
.Lj\id:
    mov         %r15, %r14                       /* k count = n-2 */

    cmp         $8, %r14
    jb          .Lk4\id
    .align 16
.Lk8\id:
    VBLOCK      0,  ymm0, ymm1, ymm2, ymm3, ymm4
    VBLOCK      32, ymm5, ymm6, ymm7, ymm8, ymm9
    add         $64, %rax
    add         $64, %rbx
    add         $64, %r12
    add         $64, %r13
    sub         $8, %r14
    cmp         $8, %r14
    jae         .Lk8\id

.Lk4\id:
    cmp         $4, %r14
    jb          .Lktail\id
    VBLOCK      0,  ymm0, ymm1, ymm2, ymm3, ymm4
    add         $32, %rax
    add         $32, %rbx
    add         $32, %r12
    add         $32, %r13
    sub         $4, %r14

.Lktail\id:
    test        %r14, %r14
    jz          .Lkdone\id
    .align 16
.Lkscal\id:
    SBLOCK
    add         $8, %rax
    add         $8, %rbx
    add         $8, %r12
    add         $8, %r13
    dec         %r14
    jnz         .Lkscal\id

.Lkdone\id:
    /* advanced (n-2)*8 bytes; row stride is n*8  ->  add 16 for next j */
    add         $16, %rax
    add         $16, %rbx
    add         $16, %r12
    add         $16, %r13
    dec         %r11
    jnz         .Lj\id

    /* advanced (n-2)*row; plane stride is n*row  ->  add 2*row for next i */
    lea         (%rax,%r9,2), %rax
    lea         (%rbx,%r9,2), %rbx
    lea         (%r12,%r9,2), %r12
    lea         (%r13,%r9,2), %r13
    dec         %r10
    jnz         .Li\id
    .endm

/* ---------------------------------------------------------------- */

    .globl      heat3d
    .type       heat3d, @function
heat3d:
    push        %rbx
    push        %rbp
    push        %r12
    push        %r13
    push        %r14
    push        %r15

    test        %rdi, %rdi
    jle         .Lret
    cmp         $3, %rsi
    jl          .Lret

    mov         %rsi, %r9
    shl         $3, %r9                          /* row   = n*8     */
    mov         %rsi, %r8
    imul        %rsi, %r8
    shl         $3, %r8                          /* plane = n*n*8   */
    mov         %rsi, %r15
    sub         $2, %r15                         /* cnt   = n-2     */

    vbroadcastsd .Lconst_eighth(%rip), %ymm14
    vbroadcastsd .Lconst_two(%rip), %ymm15

    .align 16
.Ltloop:
    KERNEL      rdx, rcx, 1                      /* B = f(A) */
    KERNEL      rcx, rdx, 2                      /* A = f(B) */
    dec         %rdi
    jnz         .Ltloop

.Lret:
    vzeroupper
    pop         %r15
    pop         %r14
    pop         %r13
    pop         %r12
    pop         %rbp
    pop         %rbx
    ret
    .size       heat3d, .-heat3d

    .section    .rodata
    .align      8
.Lconst_eighth:
    .double     0.125
.Lconst_two:
    .double     2.0

    .section    .note.GNU-stack,"",@progbits
