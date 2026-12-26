/* jacobi2d -- 2D five-point Jacobi stencil.
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * A and B are n*n row-major buffers.  For each of tsteps steps:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * with 1 <= i,j <= n-2.  The border rows and columns of both arrays are
 * read as boundary data and are never written.
 *
 * Structure: one row sweep per half step.  A 4-double AVX chunk at column j
 * of row i needs five loads:
 *         center A[i][j..j+3]
 *         left   A[i][j-1..j+2]
 *         right  A[i][j+1..j+4]
 *         up     A[i-1][j..j+3]
 *         down   A[i+1][j..j+3]
 * Since all arithmetic is elementwise, every YMM lane reproduces the scalar
 * expression exactly (same operation order as the C formula; the single
 * multiply by 0.2 happens after the four additions).
 * Invariants maintained for a whole sweep (rbp = 8*n):
 *         r13 = rax - rbp             (up row base vs center row base)
 *         down base = r13 + 2*rbp
 *         destination = source + r9,  r9 = dest buffer - source buffer
 * m = n - 2 interior columns per row are processed as floor(m/4) YMM chunks
 * plus an (m & 3) element scalar tail with VEX scalar instructions.
 * Only SSE2/AVX instructions are used; no AVX-512, no FMA, no calls.
 */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function

jacobi2d:
        .byte   0xf3, 0x0f, 0x1e, 0xfa          /* endbr64 (NOP if CET off)  */
        push    %rbp                             /* rbp -> row stride 8*n     */
        push    %rbx                             /* rbx -> YMM chunks per row */
        push    %r12                             /* r12 -> interior rows left */
        push    %r13                             /* r13 -> neighbour row base */
        sub     $8, %rsp

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        vbroadcastsd .Lcst02(%rip), %ymm5        /* all four lanes = 0.2      */

        mov     %rsi, %rbp
        shl     $3, %rbp                         /* rbp = 8*n = row stride    */
        lea     -2(%rsi), %rbx                   /* rbx = m = n - 2           */
        mov     %rbx, %r10
        and     $3, %r10                         /* r10 = m mod 4 (tail len)  */
        shr     $2, %rbx                         /* rbx = m / 4  (YMM chunks) */

        test    %rdi, %rdi
        je      .Ldone                           /* defensive: tsteps == 0    */

.Ltimestep:
        /* ============== half step 1:  B[i][j] <- f(A) ============== */
        lea     8(%rdx), %r13                    /* r13 = &A[0][1]            */
        lea     8(%rdx,%rbp), %rax               /* rax = &A[1][1]            */
        mov     %rcx, %r9
        sub     %rdx, %r9                        /* r9 = B - A                */
        lea     -2(%rsi), %r12                   /* interior row count = n-2  */

.LrowA:
        mov     %rbx, %r11
        test    %r11, %r11
        je      .LtailA
.LvecA:
        vmovupd -8(%rax), %ymm1                  /* A[i][j-1 .. j+2]          */
        vmovupd (%rax), %ymm0                    /* A[i][j   .. j+3]          */
        vmovupd 8(%rax), %ymm2                   /* A[i][j+1 .. j+4]          */
        vmovupd (%r13), %ymm3                    /* A[i-1][j .. j+3]          */
        vmovupd (%r13,%rbp,2), %ymm4             /* A[i+1][j .. j+3]          */
        vaddpd  %ymm1, %ymm0, %ymm0              /* + left                    */
        vaddpd  %ymm2, %ymm0, %ymm0              /* + right                   */
        vaddpd  %ymm4, %ymm0, %ymm0              /* + A[i+1][j]               */
        vaddpd  %ymm3, %ymm0, %ymm0              /* + A[i-1][j]               */
        vmulpd  %ymm5, %ymm0, %ymm0              /* * 0.2                     */
        vmovupd %ymm0, (%rax,%r9)                /* -> B[i][j .. j+3]         */
        add     $32, %rax
        add     $32, %r13
        dec     %r11
        jne     .LvecA
.LtailA:
        mov     %r10, %r11
        test    %r11, %r11
        je      .LrowAdone
.LscaA:
        vmovsd  -8(%rax), %xmm1                  /* A[i][j-1]                 */
        vmovsd  (%rax), %xmm2                    /* A[i][j]                   */
        vaddsd  %xmm1, %xmm2, %xmm0              /* center + left             */
        vmovsd  8(%rax), %xmm2                   /* A[i][j+1]                 */
        vaddsd  %xmm2, %xmm0, %xmm0              /* + right                   */
        vmovsd  (%r13,%rbp,2), %xmm2             /* A[i+1][j]                 */
        vaddsd  %xmm2, %xmm0, %xmm0              /* + down                    */
        vmovsd  (%r13), %xmm2                    /* A[i-1][j]                 */
        vaddsd  %xmm2, %xmm0, %xmm0              /* + up                      */
        vmulsd  %xmm5, %xmm0, %xmm0              /* * 0.2                     */
        vmovsd  %xmm0, (%rax,%r9)                /* -> B[i][j]                */
        add     $8, %rax
        add     $8, %r13
        dec     %r11
        jne     .LscaA
.LrowAdone:
        add     $16, %rax                        /* &A[i][1] -> &A[i+1][1]    */
        add     $16, %r13
        dec     %r12
        jne     .LrowA

        /* ============== half step 2:  A[i][j] <- f(B) ============== */
        lea     8(%rcx), %r13                    /* r13 = &B[0][1]            */
        lea     8(%rcx,%rbp), %rax               /* rax = &B[1][1]            */
        mov     %rdx, %r9
        sub     %rcx, %r9                        /* r9 = A - B                */
        lea     -2(%rsi), %r12

.LrowB:
        mov     %rbx, %r11
        test    %r11, %r11
        je      .LtailB
.LvecB:
        vmovupd -8(%rax), %ymm1                  /* B[i][j-1 .. j+2]          */
        vmovupd (%rax), %ymm0                    /* B[i][j   .. j+3]          */
        vmovupd 8(%rax), %ymm2                   /* B[i][j+1 .. j+4]          */
        vmovupd (%r13), %ymm3                    /* B[i-1][j .. j+3]          */
        vmovupd (%r13,%rbp,2), %ymm4             /* B[i+1][j .. j+3]          */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rax,%r9)                /* -> A[i][j .. j+3]         */
        add     $32, %rax
        add     $32, %r13
        dec     %r11
        jne     .LvecB
.LtailB:
        mov     %r10, %r11
        test    %r11, %r11
        je      .LrowBdone
.LscaB:
        vmovsd  -8(%rax), %xmm1
        vmovsd  (%rax), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm0
        vmovsd  8(%rax), %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r13,%rbp,2), %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r13), %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%r9)                /* -> A[i][j]                */
        add     $8, %rax
        add     $8, %r13
        dec     %r11
        jne     .LscaB
.LrowBdone:
        add     $16, %rax
        add     $16, %r13
        dec     %r12
        jne     .LrowB

        dec     %rdi
        jne     .Ltimestep

.Ldone:
        vzeroupper
        add     $8, %rsp
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        xor     %eax, %eax
        ret

        .size   jacobi2d, . - jacobi2d

        .section .rodata
        .balign 32
.Lcst02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
