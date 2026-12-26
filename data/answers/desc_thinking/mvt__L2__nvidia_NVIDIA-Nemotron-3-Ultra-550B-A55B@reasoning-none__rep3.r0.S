#include <sys/reg.h>
#include <sys/asm.h>

.text
.balign 32
.globl mvt
.type mvt, @function
mvt:
    /* Registers (System V AMD64 ABI):
     *   RDI = n
     *   RSI = x1
     *   RDX = x2
     *   RCX = y_1
     *   R8  = y_2
     *   R9  = A
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          /* n */
    movq    %rsi, %r14          /* x1 */
    movq    %rdx, %r15          /* x2 */
    movq    %rcx, %r12          /* y_1 */
    movq    %r8,  %r13          /* y_2 */
    movq    %r9,  %rbx          /* A */

    testq   %rbp, %rbp
    jle     .Lexit

    /* Loop over i = 0 .. n-1 */
    xorq    %rax, %rax          /* i = 0 */
    .balign 16
.Louter:
    /* y1_i = y_1[i] */
    vmovsd  (%r12,%rax,8), %xmm0
    /* y2_i = y_2[i] */
    vmovsd  (%r13,%rax,8), %xmm1

    /* Base pointer for row i of A */
    leaq    (%rbx,%rax,8), %rdi
    imulq   $0, %rbp, %rdx      /* dummy to keep %rbp alive; not needed */
    /* Actually compute row base: A + i*n*8 */
    imulq   %rbp, %rax, %rdx    /* rdx = i*n */
    leaq    (%rbx,%rdx,8), %rdi /* rdi = &A[i*n] */

    /* Pointers for x1 and x2 accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2 /* sum1 vector */
    vxorpd  %ymm3, %ymm3, %ymm3 /* sum2 vector */

    /* Inner loop over j, vectorized by 4 (AVX2, 256-bit = 4 doubles) */
    xorq    %rcx, %rcx          /* j = 0 */
    .balign 16
.Linner_vec:
    cmpq    %rbp, %rcx
    jae     .Linner_scalar

    /* Load A[i][j..j+3] */
    vmovupd (%rdi,%rcx,8), %ymm4
    /* Load y_1[j..j+3] */
    vmovupd (%r12,%rcx,8), %ymm5
    /* Load y_2[j..j+3] */
    vmovupd (%r13,%rcx,8), %ymm6

    /* Broadcast y1_i and y2_i to vectors */
    vbroadcastsd %xmm0, %ymm7
    vbroadcastsd %xmm1, %ymm8

    /* sum1 += A_row * y1_i */
    vmulpd  %ymm7, %ymm4, %ymm9
    vaddpd  %ymm9, %ymm2, %ymm2
    /* sum2 += A_col * y2_i; A_col is A[j][i] -- not contiguous! */
    /* Cannot vectorize A^T access easily. Fall back to scalar for x2. */
    /* Instead, we compute x1 vectorized and x2 scalar in the same loop. */
    /* But we already loaded y_2 vector. Let's do x2 scalar per element. */

    /* Process 4 elements for x1 (vector), and 4 elements for x2 (scalar) */
    /* x1 update is vectorized above. */

    /* x2 scalar updates */
    vmovsd  (%rdi,%rcx,8), %xmm9        /* A[i][j]   */
    vmovsd  8(%rdi,%rcx,8), %xmm10      /* A[i][j+1] */
    vmovsd  16(%rdi,%rcx,8), %xmm11     /* A[i][j+2] */
    vmovsd  24(%rdi,%rcx,8), %xmm12     /* A[i][j+3] */

    /* Load x2[j..j+3] */
    vmovupd (%r15,%rcx,8), %ymm13
    /* Load y_2[j..j+3] already in %ymm6 */

    /* x2[j] += A[j][i] * y2_i -> but we have A[i][j]. Need A[j][i]. */
    /* This is the transpose access. Cannot use row i for x2. */
    /* We must load column i of A for x2. */
    /* Abandon fused loop. Separate loops are better. */

    /* Revert: do x1 in vector loop, x2 in separate scalar loop. */
    jmp     .Labort_fused

.Labort_fused:
    /* We jumped here to exit the fused attempt. */
    /* But we already modified %ymm2. Need to restart. */
    /* Better to structure code cleanly: two separate loops. */

    /* Let's restart outer loop with clean approach. */
    jmp     .Louter_clean
    /* We'll never reach here because of jmp above, but assembler needs it. */
    addq    $4, %rcx
    jmp     .Linner_vec

.Linner_scalar:
    /* Scalar remainder for x1 */
    testq   %rcx, %rcx
    jz      .Lx1_done
    /* Actually we need to handle remainder after vector loop. */
    /* But we aborted. Let's do clean version. */
    jmp     .Louter_clean

.Lx1_done:
    /* Horizontal sum of %ymm2 -> x1[i] */
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovsd  %xmm2, (%r14,%rax,8)
    /* x2 will be done in separate loop */
    jmp     .Lnext_i

/* Clean implementation: separate loops for x1 and x2 */
.Louter_clean:
    /* We are at outer loop start with i in %rax. */
    /* Re-initialize for clean loops. */
    /* x1[i] += sum_j A[i][j] * y_1[j] */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rcx, %rcx
    .balign 16
.Lx1_vec:
    cmpq    %rbp, %rcx
    jae     .Lx1_scalar
    vmovupd (%rbx,%rdx,8), %ymm4        /* A[i][j..j+3], rdx = i*n + j */
    vmovupd (%r12,%rcx,8), %ymm5        /* y_1[j..j+3] */
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rcx
    addq    $4, %rdx
    jmp     .Lx1_vec

.Lx1_scalar:
    /* Remainder for x1 */
    subq    %rcx, %rbp
    jz      .Lx1_hsum
    /* Actually better: compute remainder with scalar loop using original n. */
    /* Let's use a separate index. */
    movq    %rbp, %rdi          /* n */
    /* We have processed up to %rcx (multiple of 4). */
    .balign 4
.Lx1_rem:
    cmpq    %rcx, %rdi
    jbe     .Lx1_hsum
    vmovsd  (%rbx,%rdx,8), %xmm4
    vmovsd  (%r12,%rcx,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rcx
    incq    %rdx
    jmp     .Lx1_rem

.Lx1_hsum:
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovsd  (%r14,%rax,8), %xmm4    /* load current x1[i] */
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)    /* store x1[i] */

    /* Now x2[i] += sum_j A[j][i] * y_2[j] */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rcx, %rcx              /* j = 0 */
    movq    %rax, %rdx              /* i */
    .balign 16
.Lx2_loop:
    cmpq    %rbp, %rcx
    jae     .Lx2_done
    /* Load A[j][i] = A[j*n + i] */
    vmovsd  (%rbx,%rdx,8), %xmm4
    vmovsd  (%r13,%rcx,8), %xmm5    /* y_2[j] */
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rcx
    addq    %rbp, %rdx              /* rdx += n (next row) */
    jmp     .Lx2_loop

.Lx2_done:
    vmovsd  (%r15,%rax,8), %xmm4    /* load current x2[i] */
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%rax,8)    /* store x2[i] */

.Lnext_i:
    incq    %rax
    cmpq    %rbp, %rax
    jl      .Louter_clean

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
