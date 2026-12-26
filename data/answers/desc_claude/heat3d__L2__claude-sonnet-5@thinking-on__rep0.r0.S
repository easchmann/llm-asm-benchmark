    .text

    /*
     * STENCIL SRC, DST
     *
     * Reads array SRC, writes interior points into array DST using the
     * 3D heat stencil:
     *   DST[i,j,k] = SRC[i,j,k] + 0.125 * ( sum of 6 neighbours - 6*center )
     *
     * Register usage (within the macro):
     *   %rax = i                %r8  = running (i)*strideI (seeded for i=1)
     *   %rcx = j                %r11 = running i_off + (j)*strideJ (seeded for j=1)
     *   %rsi = k                %rdi = running byte offset for (i,j,k)
     *   %rdx = scratch for neighbour address offsets
     *
     * Globals used (read only, not modified): %r9 = strideJ (bytes),
     *   %r10 = strideI (bytes), %rbx = n-2 (inclusive upper loop bound).
     * Constants (read only): %xmm14 = 0.125, %xmm15 = 6.0
     */
    .macro STENCIL SRC, DST
        movq    $1, %rax
        movq    %r10, %r8          /* i_off = strideI  (i = 1) */
1:
        cmpq    %rbx, %rax
        jg      2f

        leaq    (%r8,%r9,1), %r11  /* j_off = i_off + strideJ  (j = 1) */
        movq    $1, %rcx
3:
        cmpq    %rbx, %rcx
        jg      4f

        leaq    8(%r11), %rdi       /* k_off = j_off + 8  (k = 1) */
        movq    $1, %rsi
5:
        cmpq    %rbx, %rsi
        jg      6f

        movsd   (\SRC,%rdi,1), %xmm0        /* center */

        movq    %rdi, %rdx
        subq    %r10, %rdx
        movsd   (\SRC,%rdx,1), %xmm1        /* i-1 */

        movq    %rdi, %rdx
        addq    %r10, %rdx
        movsd   (\SRC,%rdx,1), %xmm2        /* i+1 */

        movq    %rdi, %rdx
        subq    %r9, %rdx
        movsd   (\SRC,%rdx,1), %xmm3        /* j-1 */

        movq    %rdi, %rdx
        addq    %r9, %rdx
        movsd   (\SRC,%rdx,1), %xmm4        /* j+1 */

        movsd   -8(\SRC,%rdi,1), %xmm5      /* k-1 */
        movsd   8(\SRC,%rdi,1), %xmm6       /* k+1 */

        addsd   %xmm2, %xmm1
        addsd   %xmm4, %xmm3
        addsd   %xmm6, %xmm5
        addsd   %xmm3, %xmm1
        addsd   %xmm5, %xmm1                /* xmm1 = sum of 6 neighbours */

        movapd  %xmm0, %xmm7
        mulsd   %xmm15, %xmm7               /* xmm7 = 6 * center */
        subsd   %xmm7, %xmm1                /* xmm1 = laplacian */
        mulsd   %xmm14, %xmm1               /* xmm1 = 0.125 * laplacian */
        addsd   %xmm0, %xmm1                /* xmm1 = result */

        movsd   %xmm1, (\DST,%rdi,1)

        addq    $8, %rdi
        incq    %rsi
        jmp     5b
6:
        addq    %r9, %r11
        incq    %rcx
        jmp     3b
4:
        addq    %r10, %r8
        incq    %rax
        jmp     1b
2:
    .endm

    .globl heat3d
    .type heat3d,@function
heat3d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* B */
    movq    %rsi, %r14          /* n */
    movq    %rdi, %r15          /* tsteps counter */

    leaq    -2(%r14), %rbx      /* ub = n - 2 */

    movq    %r14, %r9
    shlq    $3, %r9             /* strideJ = n * 8 */

    movq    %r14, %r10
    imulq   %r14, %r10          /* n*n */
    shlq    $3, %r10            /* strideI = n*n*8 */

    movsd   c0125(%rip), %xmm14
    movsd   c6(%rip), %xmm15

tstep_loop:
    testq   %r15, %r15
    jz      tstep_done

    STENCIL %r12, %r13          /* A -> B */
    STENCIL %r13, %r12          /* B -> A */

    decq    %r15
    jmp     tstep_loop

tstep_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
c0125:
    .double 0.125
c6:
    .double 6.0
