/* SyRK: C = beta*C + alpha*A*A^T   (lower triangle)          */
/* C: n×n row-major, A: n×m row-major. n,m ≥ 1.               */
/*------------------------------------------------------------*/
/* void syrk(long n, long m, double alpha, double beta,        */
/*           double *C, const double *A);                     */
/*------------------------------------------------------------*/
/* Registers (SysV ABI):                                      */
/*   rdi = n,  rsi = m,  xmm0 = alpha, xmm1 = beta            */
/*   rdx = C,  rcx = A                                          */
/*------------------------------------------------------------*/

.section .text
.align 16
.globl syrk
.type  syrk,@function
syrk:
    /*----------------- Prologue & non-volatile save ----------*/
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r13          /* n */
    mov     %rsi, %r14          /* m */
    mov     %rdx, %r12          /* C base */
    mov     %rcx, %r15          /* A base */

    /* keep alpha, beta in xmm14, xmm15 */
    vmovsd  %xmm0, %xmm14
    vmovsd  %xmm1, %xmm15

    /*----------------- Strides in bytes ----------------------*/
    lea     (%r13,%r13,8), %r8      /* ldc = n*8  (C row stride) */
    lea     (%r14,%r14,8), %r9      /* lda = m*8  (A row stride) */

    /*==================  i-loop  ==============================*/
    xor     %rax, %rax              /* i = 0 */
.L_i_loop:
    cmp     %r13, %rax
    jge     .L_done

    /*-------- scale lower triangle C[i, 0..i] by beta --------*/
    mov     %r12, %rdi              /* C base */
    imul    %r8, %rax               /* i * ldc */
    add     %rax, %rdi              /* &C[i,0] */
    xor     %rcx, %rcx              /* j = 0 */
.L_scale_loop:
    cmp     %rax, %rcx
    jg      .L_scale_done
    vmovsd  (%rdi,%rcx,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx,8)
    inc     %rcx
    jmp     .L_scale_loop
.L_scale_done:

    /*-------------------- k-loop ------------------------------*/
    xor     %rbx, %rbx              /* k = 0 */
.L_k_loop:
    cmp     %r14, %rbx
    jge     .L_k_done

    /* Broadcast A[i,k] */
    mov     %r15, %rsi              /* A base */
    mov     %rax, %rdx
    imul    %r9, %rax               /* i * lda */
    add     %rax, %rsi
    add     %rbx, %rsi              /* &A[i,k] */
    vmovsd  (%rsi), %xmm0
    vbroadcastsd %xmm0, %ymm0       /* ymm0 = [Aik Aik Aik Aik] */

    /* Inner j loop, 4 doubles per iter (AVX2) */
    xor     %rcx, %rcx              /* j = 0 */
.L_j_vec_loop:
    lea     (%rcx,4), %rdx
    cmp     %rax, %rdx
    jg      .L_j_scalar_start

    vmovupd (%rdi,%rcx,8), %ymm1    /* load C[i,j..j+3]   */
    vmovupd (%r15,%rbx,8), %ymm2    /* load A[j,k]        */
    vfmadd231pd %ymm0, %ymm2, %ymm1 /* C += Aik * A[j,k]  */
    vmovupd %ymm1, (%rdi,%rcx,8)    /* store              */
    add     $4, %rcx
    jmp     .L_j_vec_loop

.L_j_scalar_start:
    cmp     %rax, %rcx
    jg      .L_j_done
.L_j_scalar_loop:
    vmovsd  (%rdi,%rcx,8), %xmm1
    vmovsd  (%r15,%rbx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rcx,8)
    inc     %rcx
    cmp     %rax, %rcx
    jle     .L_j_scalar_loop
.L_j_done:

    inc     %rbx
    jmp     .L_k_loop
.L_k_done:

    /* next i */
    inc     %rax
    jmp     .L_i_loop

.L_done:
    /*----------------- Epilogue & return ---------------------*/
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size syrk, .-syrk
