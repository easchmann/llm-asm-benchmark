/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B := alpha * A^T * B, where A is m x m unit lower triangular
 * (diagonal taken as 1; only entries below the diagonal are read).
 *
 * Row i of the result is:
 *     B[i][:] = alpha * ( B[i][:] + sum_{k=i+1}^{m-1} A[k][i] * B[k][:] )
 *
 * Rows are processed in increasing order of i, so every row B[k][:]
 * with k > i is still unmodified when row i is computed.
 *
 * System V args: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */
    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd %xmm0, %ymm5           /* ymm5 = alpha in all 4 lanes */

    leaq    (,%rsi,8), %r12             /* r12 = 8*n = B row stride, bytes      */
    leaq    (,%rdi,8), %r13             /* r13 = 8*m = A row stride, bytes      */
    leaq    (%rdx,%r13), %r14           /* r14 = &A[i+1][i]          (i = 0)    */
    leaq    (%rcx,%r12), %r15           /* r15 = &B[i+1][0]          (i = 0)    */
    movq    %rcx, %r9                   /* r9  = &B[i][0]                       */
    xorl    %r8d, %r8d                  /* i = 0                                */

.Li_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    xorl    %eax, %eax                  /* rax = j, as a byte offset            */

    /* ---------------- 16 columns per iteration ---------------- */
.Lj16:
    leaq    128(%rax), %r10
    cmpq    %r12, %r10
    jg      .Lj4
    vmovupd (%r9,%rax), %ymm0           /* acc0..3 = B[i][j .. j+15]            */
    vmovupd 32(%r9,%rax), %ymm1
    vmovupd 64(%r9,%rax), %ymm2
    vmovupd 96(%r9,%rax), %ymm3
    movq    %r14, %r11                  /* r11 = &A[i+1][i]                     */
    leaq    (%r15,%rax), %rbx           /* rbx = &B[i+1][j]                     */
    movq    %rdi, %r10
    subq    %r8, %r10
    decq    %r10                        /* r10 = m-1-i = number of k steps      */
    testq   %r10, %r10
    jle     .Lk16_done
.Lk16:
    vbroadcastsd (%r11), %ymm4          /* A[k][i]                              */
    vfmadd231pd (%rbx), %ymm4, %ymm0
    vfmadd231pd 32(%rbx), %ymm4, %ymm1
    vfmadd231pd 64(%rbx), %ymm4, %ymm2
    vfmadd231pd 96(%rbx), %ymm4, %ymm3
    addq    %r13, %r11                  /* &A[k+1][i]                           */
    addq    %r12, %rbx                  /* &B[k+1][j]                           */
    decq    %r10
    jnz     .Lk16
.Lk16_done:
    vmulpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm0, (%r9,%rax)
    vmovupd %ymm1, 32(%r9,%rax)
    vmovupd %ymm2, 64(%r9,%rax)
    vmovupd %ymm3, 96(%r9,%rax)
    addq    $128, %rax
    jmp     .Lj16

    /* ---------------- 4 columns per iteration ---------------- */
.Lj4:
    leaq    32(%rax), %r10
    cmpq    %r12, %r10
    jg      .Ltail
    vmovupd (%r9,%rax), %ymm0
    movq    %r14, %r11
    leaq    (%r15,%rax), %rbx
    movq    %rdi, %r10
    subq    %r8, %r10
    decq    %r10
    testq   %r10, %r10
    jle     .Lk4_done
.Lk4:
    vbroadcastsd (%r11), %ymm4
    vfmadd231pd (%rbx), %ymm4, %ymm0
    addq    %r13, %r11
    addq    %r12, %rbx
    decq    %r10
    jnz     .Lk4
.Lk4_done:
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax)
    addq    $32, %rax
    jmp     .Lj4

    /* ---------------- masked tail: 1..3 columns ---------------- */
.Ltail:
    cmpq    %r12, %rax
    je      .Lrow_done                  /* no leftover columns                  */
    movq    %r12, %r11
    subq    %rax, %r11
    shrq    $3, %r11                    /* t = number of leftover columns (1-3) */
    leaq    .Lmasks(%rip), %rbx
    shlq    $5, %r11                    /* t * 32                               */
    vmovupd -32(%rbx,%r11), %ymm6       /* lane mask for t columns              */

    vmaskmovpd (%r9,%rax), %ymm6, %ymm0 /* acc = B[i][tail] (masked lanes = 0)  */
    movq    %r14, %r11
    leaq    (%r15,%rax), %rbx
    movq    %rdi, %r10
    subq    %r8, %r10
    decq    %r10
    testq   %r10, %r10
    jle     .Lkt_done
.Lkt:
    vbroadcastsd (%r11), %ymm4
    vmaskmovpd (%rbx), %ymm6, %ymm1
    vfmadd231pd %ymm1, %ymm4, %ymm0
    addq    %r13, %r11
    addq    %r12, %rbx
    decq    %r10
    jnz     .Lkt
.Lkt_done:
    vmulpd  %ymm5, %ymm0, %ymm0
    vmaskmovpd %ymm0, %ymm6, (%r9,%rax) /* maskmov suppresses faults on 0 lanes */

.Lrow_done:
    addq    %r12, %r9                   /* advance &B[i][0] to next row         */
    addq    %r12, %r15                  /* advance &B[i+1][0] to next row       */
    leaq    8(%r14,%r13), %r14          /* &A[i+1][i] moves by (m+1)*8 bytes    */
    incq    %r8
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   trmm, .-trmm

    .section .rodata
    .p2align 4
.Lmasks:                                /* sign-bit lane masks for 1, 2, 3 cols */
    .quad   0x8000000000000000, 0, 0, 0
    .quad   0x8000000000000000, 0x8000000000000000, 0, 0
    .quad   0x8000000000000000, 0x8000000000000000, 0x8000000000000000, 0

    .section .note.GNU-stack,"",@progbits
