        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* ymm0 = 4 x alpha, ymm1 = 4 x beta (initially xmm0 = alpha, xmm1 = beta) */
        vbroadcastsd %xmm0, %ymm0
        vbroadcastsd %xmm1, %ymm1

        movq    %rsi, %r14
        shlq    $3, %r14                /* r14 = 8*nj : row byte stride of C and B */
        movq    %rsi, %r12
        shrq    $2, %r12                /* r12 = nj/4 : 4-double blocks per row    */

        /* rdi = ni, rsi = nj, rdx = nk (kept), rcx = C row base,        */
        /* r8 = running A[i,k] pointer, r9 = B base, r10 = running B ptr */

        testq   %rdi, %rdi              /* ni >= 1 guaranteed, guard is harmless */
        je      .L_ret

.L_i:
        /* ---------------- beta pass: C[i,j] *= beta, j = 0..nj-1 ---------------- */
        movq    %rcx, %rax              /* running C pointer                       */
        movq    %r12, %r11              /* block counter                           */
        testq   %r11, %r11
        je      .L_beta_tail
.L_beta_vec:
        vmulpd  (%rax), %ymm1, %ymm2    /* 4 elements, 32 bytes                    */
        vmovupd %ymm2, (%rax)
        addq    $32, %rax
        decq    %r11
        jne     .L_beta_vec
.L_beta_tail:
        testl   $2, %esi                /* nj & 2 -> one 2-double chunk            */
        je      .L_beta_1
        vmulpd  (%rax), %xmm1, %xmm2    /* 2 elements, 16 bytes                    */
        vmovupd %xmm2, (%rax)
        addq    $16, %rax
.L_beta_1:
        testl   $1, %esi                /* nj & 1 -> one scalar element            */
        je      .L_k_begin
        vmulsd  (%rax), %xmm1, %xmm2    /* 1 element, 8 bytes                      */
        vmovsd  %xmm2, (%rax)

        /* ---------------- k loop: C[i,j] += alpha*A[i,k]*B[k,j] ---------------- */
.L_k_begin:
        movq    %r9, %r10               /* r10 = B[0,0], one B row per k step      */
        movq    %rdx, %r13              /* k counter = nk                          */
        testq   %r13, %r13              /* nk >= 1 guaranteed, guard is harmless   */
        je      .L_i_next
.L_k:
        vmulsd  (%r8), %xmm0, %xmm7     /* a = alpha * A[i,k]  (rounded once)      */
        vbroadcastsd %xmm7, %ymm3       /* ymm3 = 4 x a                            */

        movq    %rcx, %rax              /* running C element pointer               */
        movq    %r12, %r11              /* block counter                           */
        testq   %r11, %r11
        je      .L_acc_tail
.L_acc_vec:
        vmulpd  (%r10), %ymm3, %ymm2    /* a * B[k,j..j+3]                         */
        vaddpd  (%rax), %ymm2, %ymm2    /* C[i,j..j+3] + that                      */
        vmovupd %ymm2, (%rax)
        addq    $32, %rax
        addq    $32, %r10
        decq    %r11
        jne     .L_acc_vec
.L_acc_tail:
        testl   $2, %esi
        je      .L_acc_1
        vmulpd  (%r10), %xmm3, %xmm2    /* 2-double tail                           */
        vaddpd  (%rax), %xmm2, %xmm2
        vmovupd %xmm2, (%rax)
        addq    $16, %rax
        addq    $16, %r10
.L_acc_1:
        testl   $1, %esi
        je      .L_k_next
        vmulsd  (%r10), %xmm7, %xmm2    /* scalar tail                             */
        vaddsd  (%rax), %xmm2, %xmm2
        vmovsd  %xmm2, (%rax)
        addq    $8, %rax
        addq    $8, %r10
.L_k_next:
        addq    $8, %r8                 /* A[i,k+1] ; after nk steps -> A[i+1,0]   */
        decq    %r13
        jne     .L_k

.L_i_next:
        addq    %r14, %rcx              /* C[i+1,0]                                */
        decq    %rdi
        jne     .L_i

.L_ret:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
