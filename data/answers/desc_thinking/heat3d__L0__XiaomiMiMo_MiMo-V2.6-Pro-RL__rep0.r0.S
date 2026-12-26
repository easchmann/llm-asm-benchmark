/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Arrays are n*n*n doubles, k fastest (row stride = 8n bytes,
 * plane stride = 8n*n bytes).
 *
 * Register plan (registers not touched by the inner loops are set once):
 *   r12 =  s1 = 8n           r13 =  s2 = 8n*n
 *   rbx = -s1                rbp = -s2
 *   r14 = n-2 (interior count per dimension)
 *   r15 = (n-2)/4 (number of 4-wide vector chunks per row)
 *   rdi = t loop counter
 *   rax = i counter, rcx = j counter
 *   rdx = source pointer (current (i,j,k)), rsi = destination pointer
 *   r8  = source pointer of row  j-1 (same i, k)  -> j-1 neighbour
 *   r9  = source pointer of plane i-1 (same j, k) -> i-1 neighbour
 *   r10 = vector chunk counter, r11 = scalar tail counter
 *   ymm15/xmm15 = 0.125 broadcast
 *
 * Only interior elements (1..n-2) are touched; every load stays inside
 * the arrays (nearest neighbours of interior elements are interior or
 * boundary elements, which are valid memory).
 */

        .text

        /* --------------------------------------------------------------
         * PHASE: one complete sweep  dst <- f(src)  over the interior.
         * \srcdisp/\dstdisp are the stack offsets of the saved base
         * pointers (A at 8(%rsp), B at 0(%rsp)).
         * Numeric local labels 1..6 allow two expansions of the macro.
         * -------------------------------------------------------------- */
        .macro  PHASE srcdisp, dstdisp

        movq    \srcdisp(%rsp), %rdx
        leaq    8(%rdx,%r12), %rdx
        addq    %r13, %rdx                /* src(1,1,1)   */
        movq    \dstdisp(%rsp), %rsi
        leaq    8(%rsi,%r12), %rsi
        addq    %r13, %rsi                /* dst(1,1,1)   */
        leaq    (%rdx,%rbx), %r8          /* ptr of  j-1 row   */
        leaq    (%rdx,%rbp), %r9          /* ptr of  i-1 plane */

        movq    %r14, %rax                /* i = n-2 ... 1     */
1:
        movq    %r14, %rcx                /* j = n-2 ... 1     */
2:
        movq    %r15, %r10                /* vector chunks     */
        testq   %r10, %r10
        jz      3f
        .p2align 4
4:
        /* ---- 4 elements at once (AVX, 256 bit) ---- */
        vmovupd  (%rdx), %ymm0            /* C        */
        vmovupd  (%rdx,%r13), %ymm1       /* i+1      */
        vmovupd  (%r9), %ymm2             /* i-1      */
        vmovupd  (%rdx,%r12), %ymm3       /* j+1      */
        vmovupd  (%r8), %ymm4             /* j-1      */
        vmovupd  8(%rdx), %ymm5           /* k+1      */
        vmovupd  -8(%rdx), %ymm6          /* k-1      */

        vaddpd   %ymm0, %ymm0, %ymm7      /* 2*C                */
        vsubpd   %ymm7, %ymm1, %ymm8      /* i+1 - 2C           */
        vaddpd   %ymm2, %ymm8, %ymm8      /* i+1 - 2C + i-1     */
        vmulpd   %ymm15, %ymm8, %ymm8     /* * 0.125            */
        vsubpd   %ymm7, %ymm3, %ymm9
        vaddpd   %ymm4, %ymm9, %ymm9
        vmulpd   %ymm15, %ymm9, %ymm9
        vsubpd   %ymm7, %ymm5, %ymm10
        vaddpd   %ymm6, %ymm10, %ymm10
        vmulpd   %ymm15, %ymm10, %ymm10
        vaddpd   %ymm9, %ymm8, %ymm8      /* p1 + p2            */
        vaddpd   %ymm10, %ymm8, %ymm8     /* p1 + p2 + p3       */
        vaddpd   %ymm0, %ymm8, %ymm8     /* + C                */

        vmovupd  %ymm8, (%rsi)            /* store               */

        addq     $32, %rdx
        addq     $32, %rsi
        addq     $32, %r8
        addq     $32, %r9
        decq     %r10
        jnz      4b

3:
        movq     %r14, %r11
        andq     $3, %r11                 /* tail = (n-2) & 3    */
        testq    %r11, %r11
        jz       5f
        .p2align 4
6:
        /* ---- scalar tail (<= 3 elements) ---- */
        vmovsd  (%rdx), %xmm0
        vmovsd  (%rdx,%r13), %xmm1
        vmovsd  (%r9), %xmm2
        vmovsd  (%rdx,%r12), %xmm3
        vmovsd  (%r8), %xmm4
        vmovsd  8(%rdx), %xmm5
        vmovsd  -8(%rdx), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm1, %xmm8
        vaddsd  %xmm2, %xmm8, %xmm8
        vmulsd  %xmm15, %xmm8, %xmm8
        vsubsd  %xmm7, %xmm3, %xmm9
        vaddsd  %xmm4, %xmm9, %xmm9
        vmulsd  %xmm15, %xmm9, %xmm9
        vsubsd  %xmm7, %xmm5, %xmm10
        vaddsd  %xmm6, %xmm10, %xmm10
        vmulsd  %xmm15, %xmm10, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm10, %xmm8, %xmm8
        vaddsd  %xmm0, %xmm8, %xmm8

        vmovsd  %xmm8, (%rsi)

        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     6b

5:
        /* next row: pointers are now at k = n-1 of the current row,
           the next row starts 16 bytes later (8n - 8(n-2) = 16)      */
        leaq    16(%rdx), %rdx
        leaq    16(%rsi), %rsi
        leaq    16(%r8), %r8
        leaq    16(%r9), %r9
        decq    %rcx
        jnz     2b

        /* next plane: 8n*n - (n-2)*8n = 16n = 2*s1 */
        leaq    (%rdx,%r12,2), %rdx
        leaq    (%rsi,%r12,2), %rsi
        leaq    (%r8,%r12,2), %r8
        leaq    (%r9,%r12,2), %r9
        decq    %rax
        jnz     1b

        .endm

        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rdx                 /* A  -> 8(%rsp) */
        pushq   %rcx                 /* B  -> 0(%rsp) */

        leaq    (,%rsi,8), %r12      /* s1 = 8*n            */
        movq    %rsi, %rax
        imulq   %rsi, %rax           /* n*n                 */
        leaq    (,%rax,8), %r13      /* s2 = 8*n*n          */
        movq    %r12, %rbx
        negq    %rbx                 /* -s1                 */
        movq    %r13, %rbp
        negq    %rbp                 /* -s2                 */
        leaq    -2(%rsi), %r14       /* n-2                 */
        movq    %r14, %r15
        shrq    $2, %r15             /* (n-2)/4 chunks      */

        vbroadcastsd .LC0(%rip), %ymm15   /* 0.125 in 4 lanes */

        testq   %rdi, %rdi
        jle     .Ldone

.Lt:
        /* B <- f(A) , then A <- f(B) */
        PHASE   8, 0
        PHASE   0, 8

        decq    %rdi
        jnz     .Lt

.Ldone:
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size   heat3d, .-heat3d

        .section        .rodata
        .align  8
.LC0:
        .double 0.125

        .section        .note.GNU-stack,"",@progbits
