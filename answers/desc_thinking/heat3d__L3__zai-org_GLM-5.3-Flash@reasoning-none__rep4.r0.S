/*
 * heat3d.S -- 3-D heat stencil (AVX, GNU as, AT&T syntax, x86-64 SysV)
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Element (i,j,k) is at index (i*n + j)*n + k.  Per time step:
 *   B[i][j][k] = 0.125*(A[i+1][j][k] - 2A[i][j][k] + A[i-1][j][k])
 *              + 0.125*(A[i][j+1][k] - 2A[i][j][k] + A[i][j-1][k])
 *              + 0.125*(A[i][j][k+1] - 2A[i][j][k] + A[i][j][k-1])
 *              + A[i][j][k]
 * and then the same from B back into A.  Only interior points
 * (1 <= i,j,k <= n-2) are written; all boundary values stay fixed.
 *
 * The k axis is vectorized with 4 doubles per YMM register; the scalar
 * tail (up to 3 elements per row) is done with SSE/AVX scalar doubles.
 * Per element the floating point operations are performed in exactly the
 * order of the C expression above, so results are bit-identical to the
 * plain scalar C kernel (no FMA contraction is used, "2*A" == "A+A").
 *
 * Sweep macro register map:
 *   %r8  - src row i-1 (below), walking with k
 *   %r9  - dst row (same element offsets in the other array)
 *   %r10 - src row i (mid), also used with disp +-8 for k-1 / k+1 taps
 *   %r11 - src row i+1 (above)
 *   %r12 - src row j+1
 *   %r13 - src row j-1
 *   %r14 - slab (i) counter, %rbx - row (j) counter, %rax - k counters
 *   %rsi = n, %rbp = 8n (j stride, bytes), %r15 = 8n^2 (i stride, bytes)
 *   %rdx = source base, %rcx = destination base
 */

    .text
    .p2align 4
    .globl  heat3d
    .type   heat3d, @function

    .macro  STENCIL
    /* one full sweep: reads base %rdx, writes base %rcx */

    mov     %rsi, %r14
    sub     $2, %r14                    /* n-2 slabs along i */
    lea     8(%rdx, %rbp), %r8          /* &src[(0,1,1)]: below row, k=1 */
.L\@_slab:
    mov     %rsi, %rbx
    sub     $2, %rbx                    /* n-2 rows per slab */
.L\@_row:
    /* --- row pointers, each positioned at k=1 of its row --- */
    lea     (%r8, %r15), %r10           /* mid row (i)   */
    mov     %r10, %r9
    add     %rcx, %r9                   /* dst row = midrow - src + dst */
    sub     %rdx, %r9
    lea     (%r10, %r15), %r11          /* row i+1 */
    lea     (%r10, %rbp), %r12          /* row j+1 */
    mov     %r10, %r13
    sub     %rbp, %r13                  /* row j-1 */

    /* --- vector part: floor((n-2)/4) iterations of 4 doubles --- */
    mov     %rsi, %rax
    sub     $2, %rax
    shr     $2, %rax
    je      .L\@_tail
    .p2align 4, 0x90
.L\@_vec:
    vmovupd (%r10), %ymm0               /* A[i][j][k .. k+3]          */
    vmovupd (%r11), %ymm4               /* A[i+1][j][.]               */
    vaddpd  %ymm0, %ymm0, %ymm5         /* 2*A[i][j][.]               */
    vsubpd  %ymm5, %ymm4, %ymm4         /* A[i+1] - 2A                */
    vmovupd (%r8), %ymm6                /* A[i-1][j][.]               */
    vaddpd  %ymm6, %ymm4, %ymm4
    vmulpd  .LC125(%rip), %ymm4, %ymm4  /* t_i = 0.125*(...)          */
    vmovupd (%r12), %ymm6               /* A[i][j+1][.]               */
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd (%r13), %ymm7               /* A[i][j-1][.]               */
    vaddpd  %ymm7, %ymm6, %ymm6
    vmulpd  .LC125(%rip), %ymm6, %ymm6  /* t_j                        */
    vmovupd 8(%r10), %ymm7              /* A[i][j][k+1 .. k+4]        */
    vsubpd  %ymm5, %ymm7, %ymm7
    vmovupd -8(%r10), %ymm2             /* A[i][j][k-1 .. k+2]        */
    vaddpd  %ymm2, %ymm7, %ymm7
    vmulpd  .LC125(%rip), %ymm7, %ymm7  /* t_k                        */
    vaddpd  %ymm6, %ymm4, %ymm4         /* t_i + t_j                  */
    vaddpd  %ymm7, %ymm4, %ymm4         /*       + t_k                */
    vaddpd  %ymm0, %ymm4, %ymm4         /*       + A[i][j][.]         */
    vmovupd %ymm4, (%r9)
    add     $32, %r8
    add     $32, %r9
    add     $32, %r10
    add     $32, %r11
    add     $32, %r12
    add     $32, %r13
    dec     %rax
    jne     .L\@_vec

    /* --- scalar remainder: (n-2) & 3 elements --- */
.L\@_tail:
    mov     %rsi, %rax
    sub     $2, %rax
    and     $3, %rax
    je      .L\@_rowend
    .p2align 4, 0x90
.L\@_sca:
    vmovsd  (%r10), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm5         /* 2*mid */
    vmovsd  (%r11), %xmm1
    vsubsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%r8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  .LC125(%rip), %xmm1, %xmm1  /* t_i */
    vmovsd  (%r12), %xmm2
    vsubsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%r13), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  .LC125(%rip), %xmm2, %xmm2  /* t_j */
    vmovsd  8(%r10), %xmm3
    vsubsd  %xmm5, %xmm3, %xmm3
    vmovsd  -8(%r10), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  .LC125(%rip), %xmm3, %xmm3  /* t_k */
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    add     $8, %r8
    add     $8, %r9
    add     $8, %r10
    add     $8, %r11
    add     $8, %r12
    add     $8, %r13
    dec     %rax
    jne     .L\@_sca

.L\@_rowend:
    add     $16, %r8                    /* r8 -> k=1 slot of next row (j+1) */
    dec     %rbx
    jne     .L\@_row
    lea     (%r8, %rbp, 2), %r8         /* r8 -> k=1 slot of next slab (i+1) */
    dec     %r14
    jne     .L\@_slab
    .endm

heat3d:
    endbr64
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    /* strides: %rbp = 8n (between j rows), %r15 = 8n^2 (between i slabs) */
    mov     %rsi, %rbp
    shl     $3, %rbp
    mov     %rsi, %r15
    imul    %rsi, %r15
    shl     $3, %r15

    test    %rdi, %rdi
    je      .Ldone
.Lstep:
    STENCIL                             /* A -> B */
    xchg    %rdx, %rcx
    STENCIL                             /* B -> A */
    xchg    %rdx, %rcx
    dec     %rdi
    jne     .Lstep
.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 32
.LC125:
    .double 0.125, 0.125, 0.125, 0.125
