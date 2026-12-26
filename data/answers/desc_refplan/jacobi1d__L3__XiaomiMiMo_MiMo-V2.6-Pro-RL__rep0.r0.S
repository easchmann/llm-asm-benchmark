/* jacobi1d(tsteps, n, A, B) -- System V: rdi=tsteps, rsi=n, rdx=A, rcx=B */

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        leaq    (%rdi,%rdi), %rdi           /* rdi = 2*tsteps half-steps      */
        movq    %rsi, %rax
        subq    $2, %rax                    /* n - 2 (number of interior)     */
        andq    $-4, %rax                   /* (n-2) & ~3                     */
        leaq    1(%rax), %r8                /* end index of vector part       */
        leaq    -1(%rsi), %r9               /* r9 = n - 1                     */
        vbroadcastsd .Lthree(%rip), %ymm2   /* ymm2 = [3.0 3.0 3.0 3.0]       */

.Lhalf:                                     /* one half-step: rdx -> rcx      */
        testq   %rdi, %rdi
        jle     .Ldone

        movq    $1, %rax                    /* i = 1                          */

.Lvec:                                      /* vector part: dst[i+(0..3)]     */
        cmpq    %r8, %rax
        jge     .Lsca
        vmovupd -8(%rdx,%rax,8), %ymm0      /* src[i-1 .. i+2]                */
        vmovupd  0(%rdx,%rax,8), %ymm1      /* src[i   .. i+3]                */
        vaddpd   %ymm1, %ymm0, %ymm0
        vmovupd  8(%rdx,%rax,8), %ymm1      /* src[i+1 .. i+4]                */
        vaddpd   %ymm1, %ymm0, %ymm0
        vdivpd   %ymm2, %ymm0, %ymm0        /* / 3.0                          */
        vmovupd  %ymm0, 0(%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lvec

.Lsca:                                      /* scalar tail: rest of interior  */
        cmpq    %r9, %rax                   /* i < n-1                        */
        jge     .Lswap
        vmovsd  -8(%rdx,%rax,8), %xmm0      /* src[i-1]                       */
        vaddsd   0(%rdx,%rax,8), %xmm0, %xmm0
        vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd   %xmm2, %xmm0, %xmm0        /* / 3.0 (low lane of ymm2)       */
        vmovsd   %xmm0, 0(%rcx,%rax,8)
        incq    %rax
        jmp     .Lsca

.Lswap:                                     /* swap source and destination    */
        movq    %rdx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rcx
        decq    %rdi
        jmp     .Lhalf

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.Lthree:
        .double 3.0
