/* jacobi2d: void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * AVX implementation, 8/4 doubles per iteration plus scalar tail.
 * Addition order matches the reference C code exactly:
 *   0.2 * ((((center + left) + right) + down) + up)
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d,@function

/* One full interior sweep: dst = 0.2 * stencil(src)
 *   \s = src pointer at element (1,1),  \d = dst pointer at element (1,1)
 * uses: r8 = n*8, r9 = n-2, r12 = (n-2)*8, r13 = r12&-64, rsi = r12&-32
 *       ymm15 = {0.2 x4}, xmm14 = 0.2
 * clobbers: rax, rbx, rbp, rdx, r10, r11, ymm0, ymm1
 */
        .macro  SWEEP s, d
        mov     \s, %r10
        mov     \d, %r11
        mov     %r9, %rax
10:
        mov     %r10, %rbp
        sub     %r8, %rbp                       /* row i-1 */
        lea     (%r10,%r8), %rdx                /* row i+1 */
        xor     %ebx, %ebx

        test    %r13, %r13
        jz      12f
11:
        vmovupd (%r10,%rbx), %ymm0
        vmovupd 32(%r10,%rbx), %ymm1
        vaddpd  -8(%r10,%rbx), %ymm0, %ymm0
        vaddpd  24(%r10,%rbx), %ymm1, %ymm1
        vaddpd  8(%r10,%rbx), %ymm0, %ymm0
        vaddpd  40(%r10,%rbx), %ymm1, %ymm1
        vaddpd  (%rdx,%rbx), %ymm0, %ymm0
        vaddpd  32(%rdx,%rbx), %ymm1, %ymm1
        vaddpd  (%rbp,%rbx), %ymm0, %ymm0
        vaddpd  32(%rbp,%rbx), %ymm1, %ymm1
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%r11,%rbx)
        vmovupd %ymm1, 32(%r11,%rbx)
        add     $64, %rbx
        cmp     %r13, %rbx
        jb      11b
12:
        cmp     %rsi, %rbx
        jae     14f
13:
        vmovupd (%r10,%rbx), %ymm0
        vaddpd  -8(%r10,%rbx), %ymm0, %ymm0
        vaddpd  8(%r10,%rbx), %ymm0, %ymm0
        vaddpd  (%rdx,%rbx), %ymm0, %ymm0
        vaddpd  (%rbp,%rbx), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rbx)
        add     $32, %rbx
        cmp     %rsi, %rbx
        jb      13b
14:
        cmp     %r12, %rbx
        jae     16f
15:
        vmovsd  (%r10,%rbx), %xmm0
        vaddsd  -8(%r10,%rbx), %xmm0, %xmm0
        vaddsd  8(%r10,%rbx), %xmm0, %xmm0
        vaddsd  (%rdx,%rbx), %xmm0, %xmm0
        vaddsd  (%rbp,%rbx), %xmm0, %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rbx)
        add     $8, %rbx
        cmp     %r12, %rbx
        jb      15b
16:
        add     %r8, %r10
        add     %r8, %r11
        dec     %rax
        jnz     10b
        .endm

jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* n >= 3, tsteps >= 1 guaranteed */
        mov     %rsi, %r8
        shl     $3, %r8                 /* row stride bytes */

        /* base pointers first, while rdx/rcx still hold A/B */
        lea     8(%rdx,%r8), %r14       /* &A[n + 1] */
        lea     8(%rcx,%r8), %r15       /* &B[n + 1] */

        mov     %rsi, %r9
        sub     $2, %r9                 /* interior count */
        mov     %r9, %r12
        shl     $3, %r12                /* interior bytes */
        mov     %r12, %r13
        and     $-64, %r13              /* 8-wide bound */
        mov     %r12, %rsi
        and     $-32, %rsi              /* 4-wide bound */

        vbroadcastsd .LC02(%rip), %ymm15
        vmovsd  .LC02(%rip), %xmm14

.Ltloop:
        SWEEP   %r14, %r15              /* A -> B */
        SWEEP   %r15, %r14              /* B -> A */
        dec     %rdi
        jnz     .Ltloop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC02:  .double 0.2

        .section .note.GNU-stack,"",@progbits
