/* heat3d: Jacobi-style 3D 7-point stencil, AVX implementation
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Element (i,j,k) of an n x n x n array is at index (i*n + j)*n + k.
 * Performs 2*tsteps sweeps, alternating source/destination (A->B, B->A, ...).
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdx, %r14              /* src = A                     */
        mov     %rcx, %r15              /* dst = B                     */
        lea     (%rdi,%rdi), %r11       /* number of sweeps = 2*tsteps */

        mov     %rsi, %r12
        shl     $3, %r12                /* r12 = rowbytes   = n*8      */
        mov     %rsi, %r13
        imul    %rsi, %r13
        shl     $3, %r13                /* r13 = planebytes = n*n*8    */
        sub     $2, %rsi                /* rsi = m = n-2 (interior len)*/

        mov     %r12, %rax
        neg     %rax                    /* rax = -rowbytes             */
        mov     %r13, %rdx
        neg     %rdx                    /* rdx = -planebytes           */

        vbroadcastsd .LC0(%rip), %ymm7  /* 0.125 in all lanes          */

/* ---------------- sweep loop (src -> dst) ---------------- */
.Lstep:
        mov     %r14, %r8
        add     %r13, %r8
        add     %r12, %r8               /* src row (i=1, j=1), k=0     */
        mov     %r15, %r9
        add     %r13, %r9
        add     %r12, %r9               /* dst row (i=1, j=1), k=0     */
        mov     %rsi, %rbx              /* i iterations                */

.Liloop:
        mov     %rsi, %rbp              /* j iterations                */

.Ljloop:
        lea     8(%r8), %rdi            /* src pointer at k=1          */
        lea     8(%r9), %r10            /* dst pointer at k=1          */
        mov     %rsi, %rcx              /* k count                     */
        cmp     $4, %rcx
        jl      .Lktail

/* ---- vectorized k loop: 4 doubles at a time ---- */
.Lkvec:
        vmovupd (%rdi), %ymm0                   /* c                   */
        vaddpd  %ymm0, %ymm0, %ymm1             /* 2*c                 */

        vmovupd (%rdi,%r13), %ymm2              /* i+1                 */
        vmovupd (%rdi,%rdx), %ymm3              /* i-1                 */
        vsubpd  %ymm1, %ymm2, %ymm2             /* ip - 2c             */
        vaddpd  %ymm3, %ymm2, %ymm2             /* + im                */
        vmulpd  %ymm7, %ymm2, %ymm2             /* * 0.125             */
        vaddpd  %ymm2, %ymm0, %ymm4             /* res = c + t1        */

        vmovupd (%rdi,%r12), %ymm2              /* j+1                 */
        vmovupd (%rdi,%rax), %ymm3              /* j-1                 */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4             /* res += t2           */

        vmovupd 8(%rdi), %ymm2                  /* k+1                 */
        vmovupd -8(%rdi), %ymm3                 /* k-1                 */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4             /* res += t3           */

        vmovupd %ymm4, (%r10)

        add     $32, %rdi
        add     $32, %r10
        sub     $4, %rcx
        cmp     $4, %rcx
        jge     .Lkvec

/* ---- scalar remainder ---- */
.Lktail:
        test    %rcx, %rcx
        jz      .Lkdone
.Lkloop:
        vmovsd  (%rdi), %xmm0                   /* c                   */
        vaddsd  %xmm0, %xmm0, %xmm1             /* 2*c                 */

        vmovsd  (%rdi,%r13), %xmm2              /* i+1                 */
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rdi,%rdx), %xmm2, %xmm2       /* + i-1               */
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm4

        vmovsd  (%rdi,%r12), %xmm2              /* j+1                 */
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rdi,%rax), %xmm2, %xmm2       /* + j-1               */
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4

        vmovsd  8(%rdi), %xmm2                  /* k+1                 */
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  -8(%rdi), %xmm2, %xmm2          /* + k-1               */
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4

        vmovsd  %xmm4, (%r10)

        add     $8, %rdi
        add     $8, %r10
        dec     %rcx
        jnz     .Lkloop

.Lkdone:
        add     %r12, %r8               /* next j row                  */
        add     %r12, %r9
        dec     %rbp
        jnz     .Ljloop

        lea     (%r8,%r12,2), %r8       /* skip to (i+1, j=1)          */
        lea     (%r9,%r12,2), %r9
        dec     %rbx
        jnz     .Liloop

        xchg    %r14, %r15              /* swap src/dst                */
        dec     %r11
        jnz     .Lstep

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LC0:   .double 0.125

        .section .note.GNU-stack,"",@progbits
