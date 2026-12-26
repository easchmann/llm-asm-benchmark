        .file   "jacobi1d.S"

/* ---- constants ---------------------------------------------------- */
        .section .rodata
        .p2align 5                     /* 32-byte aligned for vmovapd */
.Lthree:
        .double 3.0, 3.0, 3.0, 3.0     /* 3.0 in four lanes + scalar */

/* ---- code --------------------------------------------------------- */
        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* System V: rdi = tsteps, rsi = n, rdx = A, rcx = B           */

        testq   %rdi, %rdi
        jle     .Ldone                 /* tsteps <= 0: nothing to do   */
        leaq    (%rdi,%rdi), %rdi      /* half-steps = 2 * tsteps      */

        leaq    -1(%rsi), %r9          /* r9 = n-1 (scalar end, excl.) */
        leaq    -2(%rsi), %r8          /* r8 = n-2                     */
        andq    $-4, %r8               /* (n-2) & ~3                   */
        incq    %r8                    /* r8 = 1 + ((n-2) & ~3)        */
        /* vector part covers i = 1 .. r8-1, scalar part i = r8 .. n-2 */

        vmovapd .Lthree(%rip), %ymm2   /* 3.0, 3.0, 3.0, 3.0           */

.Lhalf:
        /* ---------------- vector part: i = 1, 5, 9, ... ------------ */
        movq    $1, %rax
        cmpq    %r8, %rax
        jge     .Lscalar

.Lvector:
        /* loads src[i-1..i+2], src[i..i+3], src[i+1..i+4]             */
        vmovupd -8(%rdx,%rax,8), %ymm0     /* src[i-1 .. i+2]          */
        vmovupd   (%rdx,%rax,8), %ymm1     /* src[i   .. i+3]          */
        vmovupd  8(%rdx,%rax,8), %ymm3     /* src[i+1 .. i+4]          */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm2, %ymm0, %ymm0        /* / 3.0                    */
        vmovupd %ymm0, (%rcx,%rax,8)       /* dst[i   .. i+3]          */
        addq    $4, %rax
        cmpq    %r8, %rax
        jl      .Lvector

        /* ---------------- scalar tail: i = r8 .. n-2 ---------------- */
.Lscalar:
        cmpq    %r9, %rax
        jge     .Lswap

.Lscalar_loop:
        vmovsd  -8(%rdx,%rax,8), %xmm0     /* src[i-1]                 */
        vaddsd    (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd   8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  .Lthree(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%rax,8)       /* dst[i]                   */
        incq    %rax
        cmpq    %r9, %rax
        jl      .Lscalar_loop

        /* ---------------- next half-step ---------------------------- */
.Lswap:
        xchgq   %rdx, %rcx                 /* swap src <-> dst         */
        decq    %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
