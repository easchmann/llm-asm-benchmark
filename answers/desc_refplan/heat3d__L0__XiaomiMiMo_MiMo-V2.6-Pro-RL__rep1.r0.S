/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 System V, AT&T syntax, GNU assembler. Uses AVX (256-bit) only.
 *
 * The body of each tstep is split into two identical half steps: A -> B and
 * then B -> A.  Both half steps run the same code, with rdx (source base) and
 * rcx (destination base) simply swapped after every half step.  The half
 * step counter in rdi is 2 * tsteps.
 *
 * Register map inside the loops:
 *   rdi  = remaining half steps
 *   rsi  = n
 *   rdx  = base of the source array
 *   rcx  = base of the destination array
 *   r15  = 8*n              (distance between two neighbouring j lines)
 *   rbx  = source line (i, j, 0)   -> used for centre and k +- 1
 *   rbp  = source line (i+1, j, 0)
 *   rax  = source line (i-1, j, 0)
 *   r12  = source line (i, j-1, 0)
 *   r13  = source line (i, j+1, 0)
 *   r14  = destination line (i, j, 0)
 *   r10  = k
 *   r11  = (exclusive) end of the current k loop
 *   r8   = remaining i iterations   (n-2)
 *   r9   = remaining j iterations   (n-2)
 *   ymm15 = 0.125 broadcast
 *
 * The six line pointers are stepped by 8*n for every j (j step) and by
 * 16*n when moving from j = n-1 of one i plane to j = 1 of the next one,
 * so no index arithmetic is done inside the hot loops (16*n = 2*8*n is
 * computed by a scale-2 lea).
 *
 * For each (i, j) the interior k range 1 .. n-2 is done as:
 *   - vector part: 1 + ((n-2) & -4) is the first k that no 4-wide chunk can
 *     start at, so chunks run while k < 1 + ((n-2) & -4);
 *   - tail: k < n-1 (at most 3 elements).
 * Together they cover exactly 1 .. n-2 and never touch a boundary element.
 *
 * The floating point order matches the C code exactly:
 *   (((0.125*di + 0.125*dj) + 0.125*dk) + centre)
 *   with each d evaluated as (neighbour1 - (c+c)) + neighbour2.
 */

        .section .rodata
        .align 32
.Lc0125:
        .double 0.125, 0.125, 0.125, 0.125

        .text
        .p2align 4
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                   /* keep 16-byte stack alignment */

        leaq    (%rdi,%rdi), %rdi          /* half steps = 2 * tsteps      */
        testq   %rdi, %rdi
        jz      .Ldone
        vmovupd .Lc0125(%rip), %ymm15      /* 0.125 in all four lanes      */

.Lhalf:
        /* ---- build the six line pointers for (i = 1, j = 1) ----
               offset of (1,1,0) is 8*n*(n+1) = 8*n*n + 8*n                    */
        movq    %rsi, %rax
        imulq   %rsi, %rax                 /* rax = n*n                     */
        leaq    (,%rax,8), %rax            /* rax = 8*n*n                   */
        leaq    (,%rsi,8), %r15            /* r15 = 8*n                     */
        leaq    (%rax,%r15,1), %r10        /* r10 = 8*n*(n+1)               */
        leaq    (%rdx,%r10,1), %rbx        /* centre line  (1,1,0)          */
        leaq    (%rcx,%r10,1), %r14        /* dest line    (1,1,0)          */
        leaq    (%rbx,%r15,1), %r13        /* (1,2,0)   -> j+1 line         */
        movq    %rbx, %r12
        subq    %r15, %r12                 /* (1,0,0)   -> j-1 line         */
        leaq    (%rbx,%rax,1), %rbp        /* (2,1,0)   -> i+1 line         */
        negq    %rax
        addq    %rbx, %rax                 /* (0,1,0)   -> i-1 line         */

        movq    %rsi, %r8
        subq    $2, %r8                    /* i = 1 .. n-2                  */
.Li:
        movq    %rsi, %r9
        subq    $2, %r9                    /* j = 1 .. n-2                  */
.Lj:
        /* ---- k: four elements at a time ---- */
        movq    %rsi, %r11
        subq    $2, %r11                   /* n-2                           */
        andq    $-4, %r11
        incq    %r11                       /* 1 + ((n-2) & -4)              */
        movl    $1, %r10d
.Lv:
        cmpq    %r11, %r10
        jge     .Ltail

        vmovupd (%rbx,%r10,8), %ymm0       /* c  = s(i,j,k..k+3)            */
        vaddpd  %ymm0, %ymm0, %ymm1        /* 2*c                           */
        vmovupd (%rbp,%r10,8), %ymm2       /* s(i+1,j,k)                    */
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rax,%r10,8), %ymm3       /* s(i-1,j,k)                    */
        vaddpd  %ymm3, %ymm2, %ymm2        /* di                            */
        vmovupd (%r13,%r10,8), %ymm3       /* s(i,j+1,k)                    */
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd (%r12,%r10,8), %ymm4       /* s(i,j-1,k)                    */
        vaddpd  %ymm4, %ymm3, %ymm3        /* dj                            */
        vmovupd 8(%rbx,%r10,8), %ymm4      /* s(i,j,k+1)                    */
        vsubpd  %ymm1, %ymm4, %ymm4
        vmovupd -8(%rbx,%r10,8), %ymm5     /* s(i,j,k-1)                    */
        vaddpd  %ymm5, %ymm4, %ymm4        /* dk                            */
        vmulpd  %ymm15, %ymm2, %ymm2       /* 0.125 * di                    */
        vmulpd  %ymm15, %ymm3, %ymm3       /* 0.125 * dj                    */
        vmulpd  %ymm15, %ymm4, %ymm4       /* 0.125 * dk                    */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2        /* + centre (added last)         */
        vmovupd %ymm2, (%r14,%r10,8)

        addq    $4, %r10
        jmp     .Lv

        /* ---- k: scalar tail (at most three points) ---- */
.Ltail:
        leaq    -1(%rsi), %r11             /* scalar loop runs while k<n-1  */
.Ls:
        cmpq    %r11, %r10
        jge     .Ljnext

        vmovsd  (%rbx,%r10,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%rbp,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rax,%r10,8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%r13,%r10,8), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%r12,%r10,8), %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  8(%rbx,%r10,8), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vmovsd  -8(%rbx,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  %xmm15, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%r10,8)

        incq    %r10
        jmp     .Ls

.Ljnext:
        /* next j: every line pointer moves to the next j line (+8*n) */
        addq    %r15, %rbx
        addq    %r15, %rbp
        addq    %r15, %rax
        addq    %r15, %r12
        addq    %r15, %r13
        addq    %r15, %r14
        decq    %r9
        jnz     .Lj

        /* next i: pointers are on j = n-1 here, +16*n puts them on j = 1 */
        leaq    (%rbx,%r15,2), %rbx
        leaq    (%rbp,%r15,2), %rbp
        leaq    (%rax,%r15,2), %rax
        leaq    (%r12,%r15,2), %r12
        leaq    (%r13,%r15,2), %r13
        leaq    (%r14,%r15,2), %r14
        decq    %r8
        jnz     .Li

        /* half step done: source and destination change roles */
        xchgq   %rdx, %rcx
        decq    %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size heat3d, .-heat3d
