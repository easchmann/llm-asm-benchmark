/*  syrk(n, m, alpha, beta, C, A)
 *
 *  C : n x n, row major   A : n x m, row major
 *
 *      for j <= i :
 *          C[i][j] = beta * C[i][j]
 *                  + sum_{k=0}^{m-1} (alpha * A[i][k]) * A[j][k]
 *      entries with j > i are left untouched.
 *
 *  x86-64 System V :  n = rdi   m = rsi   alpha = xmm0   beta = xmm1
 *                     C = rdx   A = rcx
 *
 *  Arithmetic is bit identical to the reference: one multiply by beta, then
 *  m adds in increasing k, each addend being
 *      round( round(alpha * A[i][k]) * A[j][k] ).
 *  Only vmulpd / vmulsd / vaddpd / vaddsd are used (no FMA), and the k order
 *  is preserved for every element.
 *
 *  j is processed in blocks of four (AVX: 4 doubles per ymm).  For one block
 *  the four values A[jb+t][k] lie in four different rows of A, so they are
 *  fetched with four scalar vmovsd loads and packed into a ymm with
 *  vunpcklpd / vinsertf128.  (An AVX2 gather would also work but its AT&T
 *  syntax is assembler dependent, so plain AVX loads are used instead.)
 *  0..3 leftover elements per row go through a scalar path, which also
 *  guarantees that no access is ever made for j > i or past the end of A.
 *
 *  Only AVX instructions are used; no function is called.
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15
        pushq   %rbp                 /* 5 pushes: rsp is 16-byte aligned */

        movq    %rsi, %r15
        shlq    $3, %r15             /* r15 = 8*m : row stride of A     */
        movq    %rdi, %rbp           /* rbp = n   (outer bound)         */
        movq    %rdx, %r12           /* r12 = &C[i*n][0]                */
        movq    %rcx, %r13           /* r13 = &A[i*m][0]                */
        movq    %rcx, %rsi           /* rsi = &A[0][0]  (block base)    */
        vbroadcastsd %xmm1, %ymm15   /* ymm15 = (beta,beta,beta,beta)   */
        xorq    %rbx, %rbx           /* i = 0                           */

        .p2align 4
.Lrow:
        cmpq    %rbp, %rbx
        jge     .Ldone

        movq    %r12, %r9            /* r9  = &C[i*n][jb],  jb = 0     */
        movq    %rsi, %rax           /* rax = &A[jb][0],    jb = 0     */
        leaq    1(%rbx), %rdi
        shrq    $2, %rdi             /* Nblk = (i+1) >> 2              */
        testq   %rdi, %rdi
        jz      .Ltail               /* nothing 4-wide to do           */

        .p2align 4
.Lblk:
        vmovupd (%r9), %ymm10                /* C[i][jb .. jb+3]        */
        vmulpd  %ymm15, %ymm10, %ymm8        /* acc = beta * C          */
        movq    %rax, %r10
        addq    %r15, %r10                   /* &A[jb+1][0]             */
        leaq    (%r10,%r15), %r11            /* &A[jb+2][0]             */
        leaq    (%r11,%r15), %r8             /* &A[jb+3][0]             */
        xorq    %rdx, %rdx                   /* k*8 offset              */

        .p2align 4
.Lk:
        vmulsd   (%r13,%rdx), %xmm0, %xmm4   /* s = alpha * A[i][k]     */
        vbroadcastsd %xmm4, %ymm11           /* s in four lanes         */
        vmovsd   (%rax,%rdx), %xmm10         /* e0 = A[jb+0][k]         */
        vmovsd   (%r10,%rdx), %xmm13         /* e1 = A[jb+1][k]         */
        vmovsd   (%r11,%rdx), %xmm14         /* e2 = A[jb+2][k]         */
        vmovsd   (%r8,%rdx),  %xmm9          /* e3 = A[jb+3][k]         */
        vunpcklpd %xmm13, %xmm10, %xmm10     /* [e0,e1]                 */
        vunpcklpd %xmm9,  %xmm14, %xmm14     /* [e2,e3]                 */
        vinsertf128 $1, %xmm14, %ymm10, %ymm10  /* [e0,e1,e2,e3]       */
        vmulpd  %ymm11, %ymm10, %ymm10       /* round(s * A[jb+t][k])   */
        vaddpd  %ymm10, %ymm8, %ymm8         /* acc += ...              */
        addq    $8, %rdx
        cmpq    %r15, %rdx                   /* k*8 == 8*m ?            */
        jne     .Lk

        vmovupd %ymm8, (%r9)                 /* C[i][jb .. jb+3] = acc  */
        addq    $32, %r9
        leaq    (%rax,%r15,4), %rax          /* jb += 4 rows of A       */
        decq    %rdi
        jnz     .Lblk

        /* r9 = &C[i*n][L4],  rax = &A[L4][0],  L4 = 4*Nblk             */
.Ltail:
        leaq    1(%rbx), %rdi
        andq    $3, %rdi                     /* T = (i+1) & 3           */
        je      .Lnext

        .p2align 4
.Ltj:
        vmulsd  (%r9), %xmm1, %xmm3          /* c = beta * C[i][j]      */
        xorq    %rdx, %rdx
.Ltk:
        vmulsd  (%r13,%rdx), %xmm0, %xmm4    /* alpha * A[i][k]         */
        vmulsd  (%rax,%rdx), %xmm4, %xmm5    /* (alpha*A[i][k]) * A[j][k] */
        vaddsd  %xmm5, %xmm3, %xmm3          /* c += ...                */
        addq    $8, %rdx
        cmpq    %r15, %rdx
        jne     .Ltk
        vmovsd  %xmm3, (%r9)                 /* C[i][j] = c             */
        addq    $8, %r9
        addq    %r15, %rax                   /* next row of A           */
        decq    %rdi
        jnz     .Ltj

.Lnext:
        leaq    (%r12,%rbp,8), %r12          /* next row of C : + 8*n   */
        addq    %r15, %r13                   /* next row of A : + 8*m   */
        incq    %rbx
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %rbp
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
