        .text
        .globl heat3d
        .type heat3d, @function

heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdi, %r8       /* r8 = tsteps */
        imulq   $2, %r8         /* r8 = 2*tsteps (half-steps) */

        /* r15 = 8*n*n (bytes per plane) */
        movq    %rsi, %r15
        imulq   %r15, %r15      /* n*n */
        shlq    $3, %r15        /* 8*n*n */

        /* Load 0.125 into ymm15 */
        vbroadcastsd .Lc125(%rip), %ymm15

        /* n-2 for loop bounds */
        movq    %rsi, %r13
        subq    $2, %r13        /* r13 = n-2 */

.Lhalfstep_loop:
        testq   %r8, %r8
        jz      .Ldone

        /* i loop: i from 1 to n-2 */
        movq    $1, %rbx        /* i = 1 */
.Li_loop:
        cmpq    %r13, %rbx
        jg      .Lnext_half

        /* j loop: j from 1 to n-2 */
        movq    $1, %r9         /* j = 1 */
.Lj_loop:
        cmpq    %r13, %r9
        jg      .Lnext_i

        /* Compute offset = (i*n + j)*8 */
        movq    %rbx, %rax      /* i */
        imulq   %rsi, %rax      /* i*n */
        addq    %r9, %rax       /* i*n + j */
        shlq    $3, %rax        /* multiply by 8 */

        /* Source line = A + offset */
        movq    %rdx, %r12      /* r12 = A */
        addq    %rax, %r12      /* r12 = A + offset = (i,j,0) */

        /* Destination line = B + offset */
        movq    %rcx, %r14      /* r14 = B */
        addq    %rax, %r14      /* r14 = B + offset = dest (i,j,0) */

        /* Compute line pointers relative to source */
        /* i-1 line: subtract plane size */
        movq    %r12, %rbp
        subq    %r15, %rbp      /* rbp = (i-1,j,0) */

        /* i+1 line: add plane size */
        movq    %r12, %r10
        addq    %r15, %r10      /* r10 = (i+1,j,0) */

        /* 8*n bytes per row */
        movq    %rsi, %r11
        shlq    $3, %r11        /* r11 = 8*n */

        /* j-1 line */
        movq    %r12, %r13
        subq    %r11, %r13      /* r13 = (i,j-1,0) */

        /* j+1 line */
        movq    %r12, %rdi
        addq    %r11, %rdi      /* rdi = (i,j+1,0) */

        /* k loop: k from 1 to n-2 */
        /* Vector end: 1 + ((n-2) & -4) */
        movq    %rsi, %rax
        subq    $2, %rax
        andq    $-4, %rax
        addq    $1, %rax        /* rax = vector end */

        /* k = 1 */
        movq    $1, %r11

        /* Vector loop: for k < rax, step 4 */
.Lk_vector:
        cmpq    %rax, %r11
        jge     .Lk_scalar

        /* Load all 7 values for 4 doubles at once */
        vmovupd (%r12,%r11,8), %ymm0        /* centre */
        vmovupd (%rbp,%r11,8), %ymm1        /* i-1 */
        vmovupd (%r10,%r11,8), %ymm2        /* i+1 */
        vmovupd (%r13,%r11,8), %ymm3        /* j-1 */
        vmovupd (%rdi,%r11,8), %ymm4        /* j+1 */
        vmovupd -8(%r12,%r11,8), %ymm5      /* k-1 */
        vmovupd 8(%r12,%r11,8), %ymm6       /* k+1 */

        /* d_i = (i+1) - centre + (i-1) - centre = (i+1)+ (i-1) - 2*centre */
        vsubpd  %ymm0, %ymm2, %ymm2
        vsubpd  %ymm0, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm2, %ymm1

        /* d_j = (j+1) - centre + (j-1) - centre */
        vsubpd  %ymm0, %ymm4, %ymm4
        vsubpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm4, %ymm2

        /* d_k = (k+1) - centre + (k-1) - centre */
        vsubpd  %ymm0, %ymm6, %ymm6
        vsubpd  %ymm0, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm6, %ymm3

        /* sum all differences */
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1

        /* result = centre + 0.125 * sum */
        vmulpd  %ymm15, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm0

        /* store result */
        vmovupd %ymm0, (%r14,%r11,8)

        addq    $4, %r11
        jmp     .Lk_vector

.Lk_scalar:
        cmpq    %rsi, %r11      /* compare to n */
        jge     .Lj_next

        /* Scalar version for remaining elements */
        movsd   (%r12,%r11,8), %xmm0        /* centre */
        movsd   (%rbp,%r11,8), %xmm1        /* i-1 */
        movsd   (%r10,%r11,8), %xmm2        /* i+1 */
        movsd   (%r13,%r11,8), %xmm3        /* j-1 */
        movsd   (%rdi,%r11,8), %xmm4        /* j+1 */
        movsd   -8(%r12,%r11,8), %xmm5      /* k-1 */
        movsd   8(%r12,%r11,8), %xmm6       /* k+1 */

        subsd   %xmm0, %xmm2
        subsd   %xmm0, %xmm1
        addsd   %xmm1, %xmm2

        subsd   %xmm0, %xmm4
        subsd   %xmm0, %xmm3
        addsd   %xmm3, %xmm4

        subsd   %xmm0, %xmm6
        subsd   %xmm0, %xmm5
        addsd   %xmm5, %xmm6

        addsd   %xmm2, %xmm4
        addsd   %xmm6, %xmm4

        mulsd   %xmm15, %xmm4
        addsd   %xmm0, %xmm4

        movsd   %xmm4, (%r14,%r11,8)

        incq    %r11
        jmp     .Lk_scalar

.Lj_next:
        incq    %r9
        jmp     .Lj_loop

.Lnext_i:
        incq    %rbx
        jmp     .Li_loop

.Lnext_half:
        /* swap source and destination */
        movq    %rdx, %rax
        movq    %rcx, %rdx
        movq    %rax, %rcx

        decq    %r8
        jmp     .Lhalfstep_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

.section .rodata
.align 32
.Lc125:
        .double 0.125
