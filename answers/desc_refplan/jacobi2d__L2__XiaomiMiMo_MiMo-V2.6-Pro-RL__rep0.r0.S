/* jacobi2d(long tsteps, long n, double *A, double *B)  */
/* x86-64 System V, AVX (256-bit), AT&T syntax.          */
/* The double loop over tsteps is turned into 2*tsteps   */
/* single half-steps; after every half-step the roles of */
/* the source and destination array are swapped.         */

        .text
        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        push    %rbx
        push    %r12

        vzeroupper
        vbroadcastsd .LC0(%rip), %ymm15         /* 0.2 in all four lanes     */

        lea     (%rdi,%rdi), %rdi               /* rdi = 2 * tsteps          */
        test    %rdi, %rdi
        jz      .Ldone

        /* ----- one half-step: dst = 0.2*(c + l + r + d + u) -------------- */
.Lhalfstep:
        lea     (%rdx,%rsi,8), %r10             /* r10 = src row i   = src+8n */
        mov     %rdx, %rbx                      /* rbx = src row i-1 = row 0  */
        lea     (%r10,%rsi,8), %r12             /* r12 = src row i+1 = src+16n*/
        lea     (%rcx,%rsi,8), %r11             /* r11 = dst row i   = dst+8n */
        mov     $1, %r8                         /* i = 1                      */

        /* ---- rows i = 1 .. n-2 ----------------------------------------- */
.Lrowtop:
        lea     -1(%rsi), %rax                  /* n - 1                     */
        cmp     %rax, %r8
        jge     .Lrowdone

        /* ---- vector part: columns 1, 5, 9, ... ------------------------- */
        lea     -2(%rsi), %rax                  /* n - 2                     */
        and     $-4, %rax                       /* (n-2) & -4                */
        inc     %rax                            /* 1 + ((n-2) & -4)          */
        mov     $1, %r9                         /* j = 1                     */
        cmp     %rax, %r9
        jge     .Lscalsetup

.Lvecloop:
        vmovupd (%r10,%r9,8), %ymm0             /* centre                    */
        vmovupd -8(%r10,%r9,8), %ymm1           /* left  (column j-1)        */
        vmovupd 8(%r10,%r9,8), %ymm2            /* right (column j+1)        */
        vaddpd  %ymm1, %ymm0, %ymm0             /* centre + left             */
        vaddpd  %ymm2, %ymm0, %ymm0             /*   + right                 */
        vmovupd (%r12,%r9,8), %ymm1             /* down  (row i+1)           */
        vaddpd  %ymm1, %ymm0, %ymm0             /*   + down                  */
        vmovupd (%rbx,%r9,8), %ymm2             /* up    (row i-1)           */
        vaddpd  %ymm2, %ymm0, %ymm0             /*   + up                    */
        vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.2                     */
        vmovupd %ymm0, (%r11,%r9,8)             /* store dst[i][j]           */
        add     $4, %r9
        cmp     %rax, %r9
        jl      .Lvecloop

        /* ---- scalar tail ----------------------------------------------- */
.Lscalsetup:
        lea     -1(%rsi), %rax                  /* n - 1                     */
        cmp     %rax, %r9
        jge     .Lrowadvance

.Lscalloop:
        vmovsd  (%r10,%r9,8), %xmm0             /* centre                    */
        vmovsd  -8(%r10,%r9,8), %xmm1           /* left                      */
        vmovsd  8(%r10,%r9,8), %xmm2            /* right                     */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r12,%r9,8), %xmm1             /* down                      */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rbx,%r9,8), %xmm2             /* up                        */
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)
        inc     %r9
        cmp     %rax, %r9
        jl      .Lscalloop

        /* ---- next row -------------------------------------------------- */
.Lrowadvance:
        lea     (%r10,%rsi,8), %r10             /* src row i        += 8n    */
        lea     (%rbx,%rsi,8), %rbx             /* src row i-1      += 8n    */
        lea     (%r12,%rsi,8), %r12             /* src row i+1      += 8n    */
        lea     (%r11,%rsi,8), %r11             /* dst row i        += 8n    */
        inc     %r8
        jmp     .Lrowtop

        /* ---- swap source and destination, next half-step ---------------- */
.Lrowdone:
        mov     %rdx, %rax
        mov     %rcx, %rdx
        mov     %rax, %rcx
        dec     %rdi
        jnz     .Lhalfstep

.Ldone:
        vzeroupper
        pop     %r12
        pop     %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
