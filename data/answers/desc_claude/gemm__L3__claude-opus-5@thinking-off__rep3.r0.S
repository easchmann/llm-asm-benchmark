    .text
    .globl gemm
    .type gemm, @function

/* void gemm(long ni, long nj, long nk, double alpha, double beta,
             double *C, const double *A, const double *B)
   rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
   rcx=C   r8=A    r9=B                                        */

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone

    /* broadcast alpha and beta */
    vbroadcastsd %xmm0, %ymm14        /* alpha x4 */
    vbroadcastsd %xmm1, %ymm15        /* beta  x4 */

    mov     %rdi, %r10                /* r10 = ni (row counter)      */
    mov     %rcx, %r11                /* r11 = C row pointer         */
    mov     %r8,  %r12                /* r12 = A row pointer         */

    lea     0(,%rsi,8), %r13          /* r13 = nj*8 = row stride in bytes */

.Lrow_loop:
    /* ---------------- scale C row by beta ---------------- */
    xor     %rax, %rax                /* j = 0 */
    mov     %rsi, %rbx
    and     $-4, %rbx                 /* rbx = nj rounded down to mult of 4 */
    cmp     $0, %rbx
    je      .Lbeta_tail

.Lbeta_vec:
    vmulpd  (%r11,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jb      .Lbeta_vec

.Lbeta_tail:
    cmp     %rsi, %rax
    jae     .Lbeta_done
.Lbeta_tail_loop:
    vmulsd  (%r11,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jb      .Lbeta_tail_loop
.Lbeta_done:

    /* ---------------- k loop ---------------- */
    xor     %r14, %r14                /* k = 0 */
    mov     %r9,  %r15                /* B row pointer = B + k*nj */

.Lk_loop:
    cmp     %rdx, %r14
    jae     .Lk_done

    /* s = alpha * A[i][k] */
    vmovsd  (%r12,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2      /* ymm2 = alpha*A[i][k] (x4) */

    /* skip if zero?  not required; just compute */

    xor     %rax, %rax                /* j = 0 */
    cmp     $0, %rbx
    je      .Lj_tail

.Lj_vec:
    vmulpd  (%r15,%rax,8), %ymm2, %ymm3
    vaddpd  (%r11,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    add     $4, %rax
    cmp     %rbx, %rax
    jb      .Lj_vec

.Lj_tail:
    cmp     %rsi, %rax
    jae     .Lj_done
.Lj_tail_loop:
    vmulsd  (%r15,%rax,8), %xmm2, %xmm3
    vaddsd  (%r11,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)
    add     $1, %rax
    cmp     %rsi, %rax
    jb      .Lj_tail_loop
.Lj_done:

    add     %r13, %r15                /* B += nj (next k row) */
    add     $1, %r14
    jmp     .Lk_loop

.Lk_done:
    add     %r13, %r11                /* C += nj */
    lea     0(,%rdx,8), %rax
    add     %rax, %r12                /* A += nk */
    sub     $1, %r10
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
