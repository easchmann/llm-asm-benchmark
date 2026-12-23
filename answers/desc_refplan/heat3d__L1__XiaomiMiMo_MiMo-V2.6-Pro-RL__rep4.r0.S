/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n x n arrays, i.e. element (i,j,k) lives at
 * (i*n + j)*n + k.  For every interior point (1 <= i,j,k <= n-2)
 *
 *   dst(i,j,k) = src(i,j,k)
 *              + 0.125 * (src(i+1,j,k) - 2*src(i,j,k) + src(i-1,j,k))
 *              + 0.125 * (src(i,j+1,k) - 2*src(i,j,k) + src(i,j-1,k))
 *              + 0.125 * (src(i,j,k+1) - 2*src(i,j,k) + src(i,j,k-1))
 *
 * and the roles of A and B are swapped for each of the 2*tsteps half-steps.
 *
 * Registers
 *   rdi = remaining half-steps, rsi = n
 *   rdx = base of the current source array
 *   rcx = destination base - source base  (dst line = src line + rcx)
 *   r15 = 8*n*n          size of one i-plane in bytes
 *   r11 = 1 + ((n-2) & -4)   end of the vector part along k
 *   r8  = i+1, r9 = j+1      (loop counters, tested against n)
 *   rax = source line (i,j,0)
 *   rbx = line i-1, rbp = line i+1
 *   r12 = line j-1, r13 = line j+1
 *   r14 = destination line (i,j,0), r10 = k
 *   ymm15 = 0.125 broadcast
 */
        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd .Lone_eighth(%rip), %ymm15

        /* rdi = 2 * tsteps half-steps */
        addq    %rdi, %rdi
        testq   %rdi, %rdi
        jz      .Ldone

        /* r15 = 8 * n * n */
        movq    %rsi, %r15
        imulq   %rsi, %r15
        salq    $3, %r15

        /* r11 = 1 + ((n-2) & -4) */
        leaq    -2(%rsi), %r11
        andq    $-4, %r11
        incq    %r11

        /* rcx = B - A : src line + rcx = dst line */
        subq    %rdx, %rcx

.Lhalf:
        /* rax = line(1,1) = source + 8*n*n + 8*n ; r8 = i+1 = 2 */
        leaq    (%rdx,%r15), %rax
        leaq    (%rax,%rsi,8), %rax
        movq    $2, %r8

.Li_loop:
        movq    $2, %r9                    /* r9 = j+1 = 2 */

.Lj_loop:
        leaq    (,%rsi,8), %r13            /* 8*n */
        movq    %rax, %r12
        subq    %r13, %r12                 /* line (i, j-1) */
        addq    %rax, %r13                 /* line (i, j+1) */
        movq    %rax, %rbx
        subq    %r15, %rbx                 /* line (i-1, j) */
        leaq    (%rax,%r15), %rbp          /* line (i+1, j) */
        leaq    (%rax,%rcx), %r14          /* destination line (i, j) */

        /* ---- vector part: k = 1, 5, 9, ... < r11, four elements each ---- */
        movq    $1, %r10
        cmpq    %r11, %r10
        jae     .Lk_scalar

.Lk_vector:
        vmovupd (%rax,%r10,8), %ymm0       /* c = src(i,j,k..k+3) */
        vaddpd  %ymm0, %ymm0, %ymm1        /* 2*c */

        vmovupd (%rbp,%r10,8), %ymm2       /* src(i+1,j,k..) */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%rbx,%r10,8), %ymm2, %ymm2  /* + src(i-1,j,k..) */
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0        /* c + 0.125*d_i */

        vmovupd (%r13,%r10,8), %ymm2       /* src(i,j+1,k..) */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r12,%r10,8), %ymm2, %ymm2  /* + src(i,j-1,k..) */
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0        /* + 0.125*d_j */

        vmovupd 8(%rax,%r10,8), %ymm2      /* src(i,j,k+1..k+4) */
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  -8(%rax,%r10,8), %ymm2, %ymm2  /* + src(i,j,k-1..) */
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0        /* + 0.125*d_k */

        vmovupd %ymm0, (%r14,%r10,8)

        addq    $4, %r10
        cmpq    %r11, %r10
        jb      .Lk_vector

.Lk_scalar:
        /* ---- scalar tail: k = n-2 downwards to r11 ---- */
        leaq    -2(%rsi), %r10
        cmpq    %r11, %r10
        jb      .Lk_done

.Lk_scalar_loop:
        vmovsd  (%rax,%r10,8), %xmm0       /* c = src(i,j,k) */
        vaddsd  %xmm0, %xmm0, %xmm1        /* 2*c */

        vmovsd  (%rbp,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rbx,%r10,8), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0        /* c + 0.125*d_i */

        vmovsd  (%r13,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r12,%r10,8), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0        /* + 0.125*d_j */

        vmovsd  8(%rax,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  -8(%rax,%r10,8), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0        /* + 0.125*d_k */

        vmovsd  %xmm0, (%r14,%r10,8)

        decq    %r10
        cmpq    %r11, %r10
        jae     .Lk_scalar_loop

.Lk_done:
        /* next j : line pointer += 8*n, j+1 counter, j+1 < n */
        leaq    (%rax,%rsi,8), %rax
        incq    %r9
        cmpq    %rsi, %r9
        jb      .Lj_loop

        /* next i : pointer += 2*8*n, i+1 counter, i+1 < n */
        leaq    (%rax,%rsi,8), %rax
        leaq    (%rax,%rsi,8), %rax
        incq    %r8
        cmpq    %rsi, %r8
        jb      .Li_loop

        /* half-step done: swap source and destination */
        addq    %rcx, %rdx                 /* new source = old destination */
        negq    %rcx
        decq    %rdi
        jnz     .Lhalf

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 8
.Lone_eighth:
        .double 0.125

        .section .note.GNU-stack,"",@progbits
