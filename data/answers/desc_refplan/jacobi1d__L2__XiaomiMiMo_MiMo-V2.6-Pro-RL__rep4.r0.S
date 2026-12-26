        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .align  16
jacobi1d:
        /* System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B                */

        add     %rdi, %rdi                /* rdi = 2*tsteps  (half-steps)        */
        lea     -1(%rsi), %r9             /* r9  = n-1   (exclusive interior end)*/
        lea     -2(%rsi), %rax            /* rax = n-2   (interior point count)  */
        mov     %rax, %r10
        and     $-8, %r10
        inc     %r10                      /* r10 = 1 + ((n-2) & -8)              */
        and     $-4, %rax
        lea     1(%rax), %r8              /* r8  = 1 + ((n-2) & -4)              */

        vbroadcastsd .LC0(%rip), %ymm2    /* ymm2 = (3.0, 3.0, 3.0, 3.0)         */

        test    %rdi, %rdi                /* tsteps >= 1, but stay defensive     */
        jz      .Ldone

        .p2align 4
.Lhalf:                                 /* one half-step: src -> dst             */
        mov     $1, %rax                  /* i = 1                               */

        .p2align 4
.Lv8:                                   /* 8 interior points per iteration       */
        cmp     %r10, %rax
        jge     .Lv4
        /* outputs i..i+3 : (src[i-1] + src[i] + src[i+1]) / 3                    */
        vmovupd -8(%rdx,%rax,8), %ymm0
        vaddpd   0(%rdx,%rax,8), %ymm0, %ymm0
        vaddpd   8(%rdx,%rax,8), %ymm0, %ymm0
        /* outputs i+4..i+7                                                      */
        vmovupd 24(%rdx,%rax,8), %ymm1
        vaddpd  32(%rdx,%rax,8), %ymm1, %ymm1
        vaddpd  40(%rdx,%rax,8), %ymm1, %ymm1
        vdivpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0,  0(%rcx,%rax,8)
        vdivpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx,%rax,8)
        add     $8, %rax
        jmp     .Lv8

        .p2align 4
.Lv4:                                   /* at most one 4-point group             */
        cmp     %r8, %rax
        jge     .Lsc
        vmovupd -8(%rdx,%rax,8), %ymm0
        vaddpd   0(%rdx,%rax,8), %ymm0, %ymm0
        vaddpd   8(%rdx,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0,  0(%rcx,%rax,8)
        add     $4, %rax
        jmp     .Lv4

        .p2align 4
.Lsc:                                   /* 0 .. 3 leftover points                */
        cmp     %r9, %rax
        jge     .Lswap
        vmovsd  -8(%rdx,%rax,8), %xmm0
        vaddsd   0(%rdx,%rax,8), %xmm0, %xmm0
        vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm2, %xmm0, %xmm0       /* xmm2 low lane = 3.0                 */
        vmovsd  %xmm0,  0(%rcx,%rax,8)
        add     $1, %rax
        jmp     .Lsc

.Lswap:
        xchg    %rdx, %rcx                /* swap source and destination         */
        dec     %rdi                      /* one half-step done                  */
        jnz     .Lhalf

.Ldone:                                 /* after 2*tsteps swaps: rdx = A, rcx = B */
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d


        .section .rodata
        .align  32
.LC0:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
