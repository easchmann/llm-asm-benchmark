/* jacobi2d: 2D 5-point Jacobi stencil, x86-64 SysV, GNU as (AT&T)
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * Each time step runs two sweeps:
 *   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 * for 1 <= i, j <= n-2. Border elements are never written.
 *
 * The vector path uses AVX (4 doubles per iteration, unaligned loads/stores)
 * and a scalar tail. Additions are performed in the same left-to-right order
 * as the reference expression, so results match the scalar computation bit for bit.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

/*
 * STENCIL src, dst
 *   src, dst : registers holding the base pointer of the source and
 *              destination arrays (%r8 = A, %r9 = B)
 * Register use inside the macro:
 *   r10 = stride in bytes (n*8)      r11 = n-2 (last interior index)
 *   r12 = src row i                  rbx = src row i-1
 *   rcx = src row i+1                r13 = dst row i
 *   r14 = rows remaining             r15 = column index j
 */
        .macro STENCIL src, dst
        mov     \src, %r12
        add     %r10, %r12              /* r12 = src row 1            */
        mov     \src, %rbx              /* rbx = src row 0            */
        lea     (%r12,%r10), %rcx       /* rcx = src row 2            */
        mov     \dst, %r13
        add     %r10, %r13              /* r13 = dst row 1            */
        mov     %r11, %r14              /* rows = n-2                 */

row_loop\@:
        mov     $1, %r15                /* j = 1                      */

vec_top\@:
        lea     3(%r15), %rax           /* need j+3 <= n-2            */
        cmp     %r11, %rax
        jg      scal_top\@

        vmovupd (%r12,%r15,8), %ymm0                /* A[i][j..j+3]       */
        vaddpd  -8(%r12,%r15,8), %ymm0, %ymm0       /* + A[i][j-1..]      */
        vaddpd  8(%r12,%r15,8), %ymm0, %ymm0        /* + A[i][j+1..]      */
        vaddpd  (%rcx,%r15,8), %ymm0, %ymm0         /* + A[i+1][j..]      */
        vaddpd  (%rbx,%r15,8), %ymm0, %ymm0         /* + A[i-1][j..]      */
        vmulpd  %ymm15, %ymm0, %ymm0                /* * 0.2              */
        vmovupd %ymm0, (%r13,%r15,8)
        add     $4, %r15
        jmp     vec_top\@

scal_top\@:
        cmp     %r11, %r15              /* j <= n-2 ?                 */
        jg      row_end\@

        vmovsd  (%r12,%r15,8), %xmm0
        vaddsd  -8(%r12,%r15,8), %xmm0, %xmm0
        vaddsd  8(%r12,%r15,8), %xmm0, %xmm0
        vaddsd  (%rcx,%r15,8), %xmm0, %xmm0
        vaddsd  (%rbx,%r15,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%r15,8)
        inc     %r15
        jmp     scal_top\@

row_end\@:
        add     %r10, %r12
        add     %r10, %rbx
        add     %r10, %rcx
        add     %r10, %r13
        dec     %r14
        jnz     row_loop\@
        .endm

jacobi2d:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
        mov     %rdx, %r8               /* r8 = A                     */
        mov     %rcx, %r9               /* r9 = B                     */
        mov     %rsi, %r10
        shl     $3, %r10                /* r10 = n*8 (row stride)     */
        lea     -2(%rsi), %r11          /* r11 = n-2                  */

        vbroadcastsd c02(%rip), %ymm15  /* ymm15 = {0.2, 0.2, 0.2, 0.2} */

        test    %rdi, %rdi
        jle     done

time_loop:
        STENCIL %r8, %r9                /* B = stencil(A)             */
        STENCIL %r9, %r8                /* A = stencil(B)             */
        dec     %rdi
        jnz     time_loop

done:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
c02:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
