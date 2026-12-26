/* heat3d - 3D heat equation solver using AVX vectorization along k
 * void heat3d(long tsteps, long n, double *A, double *B)
 * System V x86-64 calling convention: rdi=tsteps, rsi=n, rdx=A, rcx=B
 */

.text
.globl heat3d
.type heat3d, @function

.section .rodata
.align 16
.Lconst_0125:
    .quad 0x3FC0000000000000    /* double 0.125 */

.text

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    /* rbx=n, r12=A, r13=B, r15=tsteps */
    movq    %rsi, %rbx
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %rdi, %r15

    /* r14 = n*8 */
    movq    %rbx, %r14
    shlq    $3, %r14

    /* [rsp] = n^2*8 */
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    %rax, (%rsp)

    /* [rsp+8] = n-2 */
    leaq    -2(%rbx), %rax
    movq    %rax, 8(%rsp)

    /* [rsp+16] = n-5 */
    leaq    -5(%rbx), %rax
    movq    %rax, 16(%rsp)

    /* ymm7 = 0.125 broadcast */
    vbroadcastsd .Lconst_0125(%rip), %ymm7

.tstep_loop:
    /* ============ Half-step 1: B[i][j][k] = f(A) ============ */
    movq    (%rsp), %r10          /* r10 = n^2*8 */

    movl    $1, %edi
.i_loop_a2b:
    movq    %rdi, %rcx
    imulq   %r10, %rcx            /* rcx = i * n^2 * 8 */
    movl    $1, %esi
.j_loop_a2b:
    movq    %rsi, %rdx
    imulq   %r14, %rdx            /* rdx = j * n * 8 */

    movq    %rcx, %r8
    addq    %rdx, %r8
    addq    $8, %r8               /* r8 = byte offset of (i, j, 1) */

    movl    $1, %r9d              /* k = 1 */
    movq    16(%rsp), %rax        /* rax = n-5 */
    cmpq    %rax, %r9
    jg      .k_scalar_a2b

.k_vec_a2b:
    vmovupd (%r12, %r8), %ymm0           /* center[4]   */
    vmovupd -8(%r12, %r8), %ymm1         /* (k-1)[4]    */
    vmovupd 8(%r12, %r8), %ymm2          /* (k+1)[4]    */
    movq    %r8, %r11
    subq    %r14, %r11
    vmovupd (%r12, %r11), %ymm3          /* (j-1)[4]    */
    movq    %r8, %r11
    addq    %r14, %r11
    vmovupd (%r12, %r11), %ymm4          /* (j+1)[4]    */
    movq    %r8, %r11
    subq    %r10, %r11
    vmovupd (%r12, %r11), %ymm5          /* (i-1)[4]    */
    movq    %r8, %r11
    addq    %r10, %r11
    vmovupd (%r12, %r11), %ymm6          /* (i+1)[4]    */

    /* result = 0.125 * (2*center + 6 neighbors) */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    vmovupd %ymm0, (%r13, %r8)

    addq    $32, %r8
    addl    $4, %r9d
    cmpq    %rax, %r9
    jle     .k_vec_a2b

.k_scalar_a2b:
    cmpq    8(%rsp), %r9
    jg      .j_next_a2b

.k_scalar_body_a2b:
    movsd   (%r12, %r8), %xmm0
    movsd   -8(%r12, %r8), %xmm1
    movsd   8(%r12, %r8), %xmm2
    movq    %r8, %r11
    subq    %r14, %r11
    movsd   (%r12, %r11), %xmm3
    movq    %r8, %r11
    addq    %r14, %r11
    movsd   (%r12, %r11), %xmm4
    movq    %r8, %r11
    subq    %r10, %r11
    movsd   (%r12, %r11), %xmm5
    movq    %r8, %r11
    addq    %r10, %r11
    movsd   (%r12, %r11), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r13, %r8)

    addq    $8, %r8
    incl    %r9d
    cmpq    8(%rsp), %r9
    jle     .k_scalar_body_a2b

.j_next_a2b:
    incl    %esi
    cmpq    8(%rsp), %rsi
    jle     .j_loop_a2b
    incl    %edi
    cmpq    8(%rsp), %rdi
    jle     .i_loop_a2b

    /* ============ Half-step 2: A[i][j][k] = f(B) ============ */
    movq    (%rsp), %r10

    movl    $1, %edi
.i_loop_b2a:
    movq    %rdi, %rcx
    imulq   %r10, %rcx
    movl    $1, %esi
.j_loop_b2a:
    movq    %rsi, %rdx
    imulq   %r14, %rdx

    movq    %rcx, %r8
    addq    %rdx, %r8
    addq    $8, %r8

    movl    $1, %r9d
    movq    16(%rsp), %rax
    cmpq    %rax, %r9
    jg      .k_scalar_b2a

.k_vec_b2a:
    vmovupd (%r13, %r8), %ymm0
    vmovupd -8(%r13, %r8), %ymm1
    vmovupd 8(%r13, %r8), %ymm2
    movq    %r8, %r11
    subq    %r14, %r11
    vmovupd (%r13, %r11), %ymm3
    movq    %r8, %r11
    addq    %r14, %r11
    vmovupd (%r13, %r11), %ymm4
    movq    %r8, %r11
    subq    %r10, %r11
    vmovupd (%r13, %r11), %ymm5
    movq    %r8, %r11
    addq    %r10, %r11
    vmovupd (%r13, %r11), %ymm6

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0

    vmovupd %ymm0, (%r12, %r8)

    addq    $32, %r8
    addl    $4, %r9d
    cmpq    %rax, %r9
    jle     .k_vec_b2a

.k_scalar_b2a:
    cmpq    8(%rsp), %r9
    jg      .j_next_b2a

.k_scalar_body_b2a:
    movsd   (%r13, %r8), %xmm0
    movsd   -8(%r13, %r8), %xmm1
    movsd   8(%r13, %r8), %xmm2
    movq    %r8, %r11
    subq    %r14, %r11
    movsd   (%r13, %r11), %xmm3
    movq    %r8, %r11
    addq    %r14, %r11
    movsd   (%r13, %r11), %xmm4
    movq    %r8, %r11
    subq    %r10, %r11
    movsd   (%r13, %r11), %xmm5
    movq    %r8, %r11
    addq    %r10, %r11
    movsd   (%r13, %r11), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm0, %xmm0
    addsd   %xmm1, %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r12, %r8)

    addq    $8, %r8
    incl    %r9d
    cmpq    8(%rsp), %r9
    jle     .k_scalar_body_b2a

.j_next_b2a:
    incl    %esi
    cmpq    8(%rsp), %rsi
    jle     .j_loop_b2a
    incl    %edi
    cmpq    8(%rsp), %rdi
    jle     .i_loop_b2a

    /* ---- next timestep ---- */
    decq    %r15
    jnz     .tstep_loop

    /* ---- epilogue ---- */
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
