/* heat3d(tsteps, n, A, B) - GNU as, AT&T syntax, x86-64 System V.
 *
 * For each timestep:
 *   B[i][j][k] = A[i][j][k]
 *       + 0.125*(A[i+1]-2A+A[i-1]) + 0.125*(A[j+1]-2A+A[j-1])
 *       + 0.125*(A[k+1]-2A+A[k-1])
 * then the same update is performed from B into A.
 * Boundaries of both arrays are never written.
 *
 * The k axis (contiguous) is vectorized 4 doubles at a time with AVX
 * (overlapping +/- one element loads provide the k-1 / k+1 neighbours).
 * A scalar loop handles the (n-2) mod 4 remainder elements.
 */

        .text
        .globl  heat3d
        .type   heat3d,@function
        .p2align 4

/* Stack frame layout (rsp relative after prologue):
 *   0(%rsp)  prev plane base (i-1)   8(%rsp)  cur plane base (i)
 *  16(%rsp)  next plane base (i+1)  24(%rsp)  dst plane base (i)
 *  32(%rsp)  plane-loop counter     40(%rsp)  row-loop counter
 *  48(%rsp)  m = n-2                56(%rsp)  nv = m/4
 *  64(%rsp)  rem = m & 3            72(%rsp)  tsteps counter
 */
        .macro PASS
                /* plane pointers */
                movq    %r12, 0(%rsp)
                leaq    (%r12,%rbp), %rax
                movq    %rax, 8(%rsp)
                leaq    (%r12,%rbp,2), %rax
                movq    %rax, 16(%rsp)
                leaq    (%r13,%rbp), %rax
                movq    %rax, 24(%rsp)
                leaq    -2(%rbx), %rax
                movq    %rax, 32(%rsp)
                movq    %rax, 40(%rsp)
                leaq    8(%rsi), %r14           /* row offset: j=1, k=1 */
        .Lpl\@:
        .Lrw\@:
                movq    0(%rsp), %r8
                addq    %r14, %r8               /* row in plane i-1        */
                movq    8(%rsp), %r9
                addq    %r14, %r9               /* center row, plane i     */
                movq    16(%rsp), %r10
                addq    %r14, %r10              /* row in plane i+1        */
                movq    24(%rsp), %r11
                addq    %r14, %r11              /* destination row         */
                movq    %r9, %r15
                subq    %rsi, %r15              /* row j-1                 */
                leaq    (%r9,%rsi), %rdi        /* row j+1                 */

                xorl    %eax, %eax              /* byte offset, k = 1 + rax/8 */
                movq    56(%rsp), %rcx
                testq   %rcx, %rcx
                jz      .Lve\@
        .Lvec\@:
                vmovupd (%r9,%rax), %ymm0               /* center        */
                vaddpd  %ymm0, %ymm0, %ymm2             /* 2*center      */
                /* i axis: next = (%r10), prev = (%r8) */
                vmovupd (%r10,%rax), %ymm1
                vsubpd  %ymm2, %ymm1, %ymm1
                vaddpd  (%r8,%rax), %ymm1, %ymm1
                vmulpd  %ymm13, %ymm1, %ymm1
                vaddpd  %ymm1, %ymm0, %ymm0
                /* j axis: next = (%rdi), prev = (%r15) */
                vmovupd (%rdi,%rax), %ymm1
                vsubpd  %ymm2, %ymm1, %ymm1
                vaddpd  (%r15,%rax), %ymm1, %ymm1
                vmulpd  %ymm13, %ymm1, %ymm1
                vaddpd  %ymm1, %ymm0, %ymm0
                /* k axis: next = 8(%r9), prev = -8(%r9) */
                vmovupd 8(%r9,%rax), %ymm1
                vsubpd  %ymm2, %ymm1, %ymm1
                vaddpd  -8(%r9,%rax), %ymm1, %ymm1
                vmulpd  %ymm13, %ymm1, %ymm1
                vaddpd  %ymm1, %ymm0, %ymm0
                vmovupd %ymm0, (%r11,%rax)
                addq    $32, %rax
                decq    %rcx
                jnz     .Lvec\@
        .Lve\@:
                movq    64(%rsp), %rcx
                testq   %rcx, %rcx
                jz      .Lse\@
        .Lsc\@:
                vmovsd  (%r9,%rax), %xmm0
                vaddsd  %xmm0, %xmm0, %xmm2             /* 2*center      */
                vmovsd  (%r10,%rax), %xmm1
                vsubsd  %xmm2, %xmm1, %xmm1
                vaddsd  (%r8,%rax), %xmm1, %xmm1
                vmulsd  %xmm13, %xmm1, %xmm1
                vaddsd  %xmm1, %xmm0, %xmm0
                vmovsd  (%rdi,%rax), %xmm1
                vsubsd  %xmm2, %xmm1, %xmm1
                vaddsd  (%r15,%rax), %xmm1, %xmm1
                vmulsd  %xmm13, %xmm1, %xmm1
                vaddsd  %xmm1, %xmm0, %xmm0
                vmovsd  8(%r9,%rax), %xmm1
                vsubsd  %xmm2, %xmm1, %xmm1
                vaddsd  -8(%r9,%rax), %xmm1, %xmm1
                vmulsd  %xmm13, %xmm1, %xmm1
                vaddsd  %xmm1, %xmm0, %xmm0
                vmovsd  %xmm0, (%r11,%rax)
                addq    $8, %rax
                decq    %rcx
                jnz     .Lsc\@
        .Lse\@:
                addq    %rsi, %r14              /* next row (j+1) */
                decq    40(%rsp)
                jnz     .Lrw\@
                /* end of plane: shift planes, reset row offset/counter */
                leaq    8(%rsi), %r14
                movq    48(%rsp), %rax
                movq    %rax, 40(%rsp)
                movq    8(%rsp), %rax
                movq    %rax, 0(%rsp)
                movq    16(%rsp), %rax
                movq    %rax, 8(%rsp)
                addq    %rbp, %rax
                movq    %rax, 16(%rsp)
                addq    %rbp, 24(%rsp)
                decq    32(%rsp)
                jnz     .Lpl\@
        .endm

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $80, %rsp

        movq    %rdi, 72(%rsp)                  /* tsteps */
        movq    %rdx, %r12                      /* A */
        movq    %rcx, %r13                      /* B */
        movq    %rsi, %rbx                      /* n */
        movq    %rbx, %rsi
        shlq    $3, %rsi                        /* row bytes   = 8*n   */
        movq    %rsi, %rax
        imulq   %rbx, %rax
        movq    %rax, %rbp                      /* plane bytes = 8*n*n */
        leaq    -2(%rbx), %rax                  /* m = n-2 */
        movq    %rax, 48(%rsp)
        movq    %rax, %rcx
        shrq    $2, %rcx
        movq    %rcx, 56(%rsp)                  /* nv = m >> 2 */
        andl    $3, %eax
        movq    %rax, 64(%rsp)                  /* rem = m & 3 */

        vmovups .Lc125(%rip), %ymm13

        .p2align 4
.Ltime:
        PASS                                    /* A -> B */
        xchg    %r12, %r13
        PASS                                    /* B -> A */
        xchg    %r12, %r13
        decq    72(%rsp)
        jnz     .Ltime

        vzeroupper
        addq    $80, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align 32
.Lc125: .double 0.125, 0.125, 0.125, 0.125

        .section .note.GNU-stack,"",@progbits
