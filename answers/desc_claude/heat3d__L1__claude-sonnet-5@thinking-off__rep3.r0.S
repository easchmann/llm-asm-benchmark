/* heat3d.S
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * idx(i,j,k) = (i*n + j)*n + k ; byte offset = idx*8
 * Plane stride (i +/-1)  : n*n elements = n*n*8 bytes
 * Row   stride (j +/-1)  : n   elements = n*8   bytes
 * Col   stride (k +/-1)  : 1   element  = 8     bytes
 */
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
    subq    $8, %rsp

    cmpq    $3, %rsi
    jl      .LhD

    movq    %rdi, %r12      /* tsteps */
    movq    %rsi, %r13      /* n */
    movq    %rdx, %r14      /* A */
    movq    %rcx, %r15      /* B */

    testq   %r12, %r12
    jle     .LhD

.LhLoop:
    movq    %r14, %rdi
    movq    %r15, %rsi
    movq    %r13, %rdx
    call    heat3d_sweep

    movq    %r15, %rdi
    movq    %r14, %rsi
    movq    %r13, %rdx
    call    heat3d_sweep

    decq    %r12
    jnz     .LhLoop

.LhD:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d, .-heat3d

/* heat3d_sweep(src=rdi, dst=rsi, n=rdx)
 * Callee-saved regs used: rbx(j), rbp(k), r12(i), r13(n), r14(src), r15(dst)
 * All saved/restored. Caller-saved regs used freely: rax,rcx,rdx,r8,r9,r10,r11
 */
    .type heat3d_sweep, @function
heat3d_sweep:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14       /* src */
    movq    %rsi, %r15       /* dst */
    movq    %rdx, %r13       /* n */

    /* byte strides */
    movq    %r13, %r9
    imulq   %r13, %r9
    shlq    $3, %r9          /* r9 = plane_bytes = n*n*8 */

    movq    %r13, %r10
    shlq    $3, %r10         /* r10 = row_bytes = n*8 */

    /* upper bound for i,j,k (inclusive) = n-2 */
    movq    %r13, %rax
    subq    $2, %rax         /* rax = n-2 */

    vmovsd  .Lconst_eighth(%rip), %xmm15
    vbroadcastsd .Lconst_eighth(%rip), %ymm14   /* ymm14 = {0.125 x4} */
    vbroadcastsd .Lconst_two(%rip), %ymm13      /* ymm13 = {2.0 x4} */

    movq    $1, %r12         /* i = 1 */
.Lsw_i:
    cmpq    %rax, %r12
    jg      .Lsw_i_done

    movq    $1, %rbx         /* j = 1 */
.Lsw_j:
    cmpq    %rax, %rbx
    jg      .Lsw_j_done

    /* row base element index = (i*n + j)*n */
    movq    %r12, %r8
    imulq   %r13, %r8
    addq    %rbx, %r8
    imulq   %r13, %r8        /* r8 = (i*n+j)*n, element index of k=0 */
    shlq    $3, %r8          /* r8 = byte offset of k=0 in this row */

    movq    $1, %rbp         /* k = 1 */
.Lsw_k_vec:
    /* check if k..k+3 all <= rax (n-2) */
    movq    %rbp, %rcx
    addq    $3, %rcx
    cmpq    %rax, %rcx
    jg      .Lsw_k_scalar

    /* byte offset of (i,j,k) = r8 + k*8 */
    movq    %rbp, %r11
    shlq    $3, %r11
    addq    %r8, %r11        /* r11 = byte offset of (i,j,k) */

    /* center */
    vmovupd (%r14,%r11), %ymm0

    /* i+1, i-1 */
    vmovupd (%r14,%r11), %ymm1
    movq    %r11, %rdx
    addq    %r9, %rdx
    vmovupd (%r14,%rdx), %ymm1    /* A[i+1][j][k..k+3] */
    movq    %r11, %rdx
    subq    %r9, %rdx
    vmovupd (%r14,%rdx), %ymm2    /* A[i-1][j][k..k+3] */

    /* j+1, j-1 */
    movq    %r11, %rdx
    addq    %r10, %rdx
    vmovupd (%r14,%rdx), %ymm3    /* A[i][j+1][k..k+3] */
    movq    %r11, %rdx
    subq    %r10, %rdx
    vmovupd (%r14,%rdx), %ymm4    /* A[i][j-1][k..k+3] */

    /* k+1, k-1 (unaligned, offset by 8 bytes) */
    vmovupd 8(%r14,%r11), %ymm5     /* A[i][j][k+1..k+4] */
    vmovupd -8(%r14,%r11), %ymm6    /* A[i][j][k-1..k+2] */

    /* sum_i = ymm1 + ymm2 - 2*ymm0 */
    vaddpd  %ymm1, %ymm2, %ymm7
    vmulpd  %ymm13, %ymm0, %ymm8
    vsubpd  %ymm8, %ymm7, %ymm7      /* ymm7 = (i+1)+(i-1) - 2*center */

    /* sum_j */
    vaddpd  %ymm3, %ymm4, %ymm9
    vsubpd  %ymm8, %ymm9, %ymm9      /* ymm9 = (j+1)+(j-1) - 2*center */

    /* sum_k */
    vaddpd  %ymm5, %ymm6, %ymm10
    vsubpd  %ymm8, %ymm10, %ymm10    /* ymm10 = (k+1)+(k-1) - 2*center */

    /* total extra = 0.125 * (sum_i + sum_j + sum_k) */
    vaddpd  %ymm7, %ymm9, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11
    vmulpd  %ymm14, %ymm11, %ymm11

    /* result = center + extra */
    vaddpd  %ymm0, %ymm11, %ymm12

    vmovupd %ymm12, (%r15,%r11)

    addq    $4, %rbp
    jmp     .Lsw_k_vec

.Lsw_k_scalar:
    cmpq    %rax, %rbp
    jg      .Lsw_k_done

    movq    %rbp, %r11
    shlq    $3, %r11
    addq    %r8, %r11         /* byte offset of (i,j,k) */

    vmovsd  (%r14,%r11), %xmm0        /* center */

    movq    %r11, %rdx
    addq    %r9, %rdx
    vmovsd  (%r14,%rdx), %xmm1        /* i+1 */
    movq    %r11, %rdx
    subq    %r9, %rdx
    vmovsd  (%r14,%rdx), %xmm2        /* i-1 */

    movq    %r11, %rdx
    addq    %r10, %rdx
    vmovsd  (%r14,%rdx), %xmm3        /* j+1 */
    movq    %r11, %rdx
    subq    %r10, %rdx
    vmovsd  (%r14,%rdx), %xmm4        /* j-1 */

    vmovsd  8(%r14,%r11), %xmm5       /* k+1 */
    vmovsd  -8(%r14,%r11), %xmm6      /* k-1 */

    vmulsd  .Lconst_two(%rip), %xmm0, %xmm8   /* 2*center */

    vaddsd  %xmm1, %xmm2, %xmm7
    vsubsd  %xmm8, %xmm7, %xmm7

    vaddsd  %xmm3, %xmm4, %xmm9
    vsubsd  %xmm8, %xmm9, %xmm9

    vaddsd  %xmm5, %xmm6, %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10

    vaddsd  %xmm7, %xmm9, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11
    vmulsd  .Lconst_eighth(%rip), %xmm11, %xmm11

    vaddsd  %xmm0, %xmm11, %xmm12
    vmovsd  %xmm12, (%r15,%r11)

    incq    %rbp
    jmp     .Lsw_k_scalar

.Lsw_k_done:
    incq    %rbx
    jmp     .Lsw_j
.Lsw_j_done:
    incq    %r12
    jmp     .Lsw_i
.Lsw_i_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size heat3d_sweep, .-heat3d_sweep

    .section .rodata
    .align 8
.Lconst_eighth:
    .double 0.125
    .align 8
.Lconst_two:
    .double 2.0
