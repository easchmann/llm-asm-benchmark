/* call-id: 667874
 * long cholesky(long n, double *A)
 *   Cholesky factorization (lower triangular, in-place, row-major).
 *   Returns 0 on success, j+1 if column j had a non-positive pivot.
 *
 *   System V AMD64 ABI:  rdi = n, rsi = A, result in rax
 *   Uses SSE2 / AVX / AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  cholesky
    .type   cholesky, @function
cholesky:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r14              /* n                     */
    mov     %rsi, %r15              /* A                     */
    mov     %rdi, %r8
    shl     $3, %r8                 /* row stride in bytes   */
    xor     %rbx, %rbx              /* j = 0                 */
    mov     %r15, %rbp              /* rowj = A + j*stride   */

/* ------------------------------------------------------------------ */
.Ljloop:
    cmp     %r14, %rbx
    jge     .Lsuccess

/* ---- d = A[j][j] - sum_{k<j} A[j][k]^2 --------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %rcx, %rcx
    mov     %rbx, %rdx
    and     $-8, %rdx
    jz      .Lself4
.Lself8:
    vmovupd (%rbp,%rcx,8), %ymm2
    vmovupd 32(%rbp,%rcx,8), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %rcx
    cmp     %rdx, %rcx
    jb      .Lself8
.Lself4:
    vaddpd  %ymm1, %ymm0, %ymm0
    mov     %rbx, %rdx
    and     $-4, %rdx
    cmp     %rdx, %rcx
    jae     .Lselfred
    vmovupd (%rbp,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rcx
.Lselfred:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.Lselfsc:
    cmp     %rbx, %rcx
    jae     .Lselfdone
    vmovsd  (%rbp,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rcx
    jmp     .Lselfsc
.Lselfdone:
    vmovsd  (%rbp,%rbx,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1         /* d */
    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm1
    jbe     .Lfail                      /* !(d > 0) -> fail */

    vsqrtsd %xmm1, %xmm1, %xmm15        /* s = sqrt(d) */
    vmovsd  %xmm15, (%rbp,%rbx,8)

/* ---- update column j for rows i = j+1 .. n-1 --------------------- */
    lea     1(%rbx), %r9                /* i          */
    mov     %rbp, %r10
    add     %r8, %r10                   /* row i ptr  */

.Liloop4:
    lea     3(%r9), %rax
    cmp     %r14, %rax
    jge     .Liloop1

    lea     (%r10,%r8,1), %r11
    lea     (%r11,%r8,1), %r12
    lea     (%r12,%r8,1), %r13

    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    xor     %rcx, %rcx
    mov     %rbx, %rdx
    and     $-4, %rdx
    jz      .Lk4red
.Lk4:
    vmovupd (%rbp,%rcx,8), %ymm0
    vmovupd (%r10,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmovupd (%r11,%rcx,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmovupd (%r12,%rcx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmovupd (%r13,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7
    add     $4, %rcx
    cmp     %rdx, %rcx
    jb      .Lk4
.Lk4red:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm8

    vextractf128 $1, %ymm5, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm9

    vextractf128 $1, %ymm6, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm10

    vextractf128 $1, %ymm7, %xmm0
    vaddpd  %xmm0, %xmm7, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm11

.Lk4tail:
    cmp     %rbx, %rcx
    jae     .Lk4done
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmovsd  (%r10,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8
    vmovsd  (%r11,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm9, %xmm9
    vmovsd  (%r12,%rcx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm10, %xmm10
    vmovsd  (%r13,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm11, %xmm11
    inc     %rcx
    jmp     .Lk4tail
.Lk4done:
    vmovsd  (%r10,%rbx,8), %xmm0
    vsubsd  %xmm8, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbx,8)

    vmovsd  (%r11,%rbx,8), %xmm1
    vsubsd  %xmm9, %xmm1, %xmm1
    vdivsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11,%rbx,8)

    vmovsd  (%r12,%rbx,8), %xmm2
    vsubsd  %xmm10, %xmm2, %xmm2
    vdivsd  %xmm15, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rbx,8)

    vmovsd  (%r13,%rbx,8), %xmm3
    vsubsd  %xmm11, %xmm3, %xmm3
    vdivsd  %xmm15, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rbx,8)

    add     $4, %r9
    lea     (%r10,%r8,4), %r10
    jmp     .Liloop4

/* ---- leftover rows, one at a time -------------------------------- */
.Liloop1:
    cmp     %r14, %r9
    jge     .Ljnext

    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xor     %rcx, %rcx
    mov     %rbx, %rdx
    and     $-8, %rdx
    jz      .L1s4
.L1s8:
    vmovupd (%rbp,%rcx,8), %ymm0
    vmovupd 32(%rbp,%rcx,8), %ymm1
    vmulpd  (%r10,%rcx,8), %ymm0, %ymm0
    vmulpd  32(%r10,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    add     $8, %rcx
    cmp     %rdx, %rcx
    jb      .L1s8
.L1s4:
    vaddpd  %ymm5, %ymm4, %ymm4
    mov     %rbx, %rdx
    and     $-4, %rdx
    cmp     %rdx, %rcx
    jae     .L1red
    vmovupd (%rbp,%rcx,8), %ymm0
    vmulpd  (%r10,%rcx,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $4, %rcx
.L1red:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm8
.L1tail:
    cmp     %rbx, %rcx
    jae     .L1done
    vmovsd  (%rbp,%rcx,8), %xmm0
    vmulsd  (%r10,%rcx,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    inc     %rcx
    jmp     .L1tail
.L1done:
    vmovsd  (%r10,%rbx,8), %xmm0
    vsubsd  %xmm8, %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rbx,8)

    inc     %r9
    add     %r8, %r10
    jmp     .Liloop1

/* ------------------------------------------------------------------ */
.Ljnext:
    inc     %rbx
    add     %r8, %rbp
    jmp     .Ljloop

.Lsuccess:
    xor     %eax, %eax
    jmp     .Lret
.Lfail:
    lea     1(%rbx), %rax
.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
