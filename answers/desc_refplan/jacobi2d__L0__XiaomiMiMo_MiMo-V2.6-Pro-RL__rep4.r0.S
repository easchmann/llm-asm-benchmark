        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V)
 *
 * rdi  half-step counter (2 * tsteps)
 * rsi  n
 * rdx  source matrix base of the current half-step
 * rcx  destination matrix base of the current half-step
 * r10  source row i
 * rbx  source row i-1
 * r12  source row i+1
 * r11  destination row i
 * r8   remaining interior rows (n - 2)
 * r9   column index j
 * rax  scratch: 8*n stride, vector limit, scalar limit
 * ymm15 broadcast 0.2
 */
jacobi2d:
        pushq   %rbx
        pushq   %r12

        addq    %rdi, %rdi                    /* half-steps = 2 * tsteps       */
        jz      .Ldone
        vbroadcastsd .Lc02(%rip), %ymm15      /* ymm15 = (0.2, 0.2, 0.2, 0.2) */

.Lhalfstep:
        /* rebind the four row pointers for rows 1 .. n-2 */
        movq    %rsi, %rax
        shlq    $3, %rax                      /* rax = 8 * n                   */
        movq    %rdx, %rbx                    /* source row i - 1              */
        leaq    (%rdx,%rax), %r10             /* source row i                  */
        leaq    (%rdx,%rax,2), %r12           /* source row i + 1              */
        leaq    (%rcx,%rax), %r11             /* destination row i             */
        leaq    -2(%rsi), %r8                 /* n - 2 interior rows           */

.Lrow:
        /* vector part: j = 1, 5, 9, ... while j < 1 + ((n-2) & -4) */
        leaq    -2(%rsi), %rax
        andq    $-4, %rax
        incq    %rax                          /* rax = 1 + ((n-2) & -4)        */
        movq    $1, %r9                       /* j = 1                         */
        cmpq    %rax, %r9
        jae     .Lscalar_init

.Lvector_loop:
        vmovupd (%r10,%r9,8), %ymm0           /* centre          [i][j]        */
        vmovupd -8(%r10,%r9,8), %ymm1         /* left            [i][j-1]      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8), %ymm1          /* right           [i][j+1]      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm1           /* row i + 1       [i+1][j]      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm1           /* row i - 1       [i-1][j]      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%r9,8)           /* store to destination          */
        addq    $4, %r9
        cmpq    %rax, %r9
        jb      .Lvector_loop

.Lscalar_init:
        leaq    -1(%rsi), %rax                /* scalar limit = n - 1          */
.Lscalar_loop:
        cmpq    %rax, %r9
        jae     .Lrow_next

        vmovsd  (%r10,%r9,8), %xmm0
        vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
        vaddsd  (%r12,%r9,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%r9,8)
        incq    %r9
        jmp     .Lscalar_loop

.Lrow_next:
        movq    %rsi, %rax
        shlq    $3, %rax                      /* rax = 8 * n                   */
        addq    %rax, %r10
        addq    %rax, %rbx
        addq    %rax, %r12
        addq    %rax, %r11
        decq    %r8
        jnz     .Lrow

        xchgq   %rcx, %rdx                    /* swap source and destination   */
        decq    %rdi
        jnz     .Lhalfstep

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lc02:
        .double 0.2
