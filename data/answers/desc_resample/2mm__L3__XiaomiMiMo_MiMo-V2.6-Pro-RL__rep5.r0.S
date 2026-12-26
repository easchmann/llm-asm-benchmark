/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D)
 *
 *  System V AMD64 ABI:  rdi=ni, rsi=nj, rdx=nk, rcx=nl,
 *                       xmm0=alpha, xmm1=beta,
 *                       r8=tmp, r9=A,
 *                       8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
 *
 *  Algorithm (row-major):
 *      tmp(i,j) = alpha * sum_k A(i,k)*B(k,j)
 *      D(i,l)   = beta*D(i,l) + sum_j tmp(i,j)*C(j,l)
 *
 *  Stage 1 (i-k-j): tmp row is zeroed, then for every k
 *      tmp(i,:) += A(i,k) * B(k,:)      and finally scaled by alpha.
 *  Stage 2 (i-j-l): D row is scaled by beta, then for every j
 *      D(i,:)   += tmp(i,j) * C(j,:).
 *
 *  All inner loops are contiguous and vectorised 4 wide with AVX2
 *  (256-bit, 4 doubles); a scalar tail handles count % 4 elements.
 *  Unaligned loads/stores are used everywhere, so no alignment is
 *  required for any array.  No external calls are made.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        /*
         *   rsp = orig_rsp - 64
         *   0(%rsp)  = ni (saved)
         *   8(%rsp)  = tmp (saved)
         *   72(%rsp) = B   80(%rsp) = C   88(%rsp) = D
         */
        movq    %rdi, (%rsp)                  /* save ni          */
        movq    %r8, 8(%rsp)                  /* save tmp base    */
        movq    %rsi, %rbx                    /* rbx = nj         */
        movq    %rdx, %r14                    /* r14 = nk         */
        movq    %rcx, %r13                    /* r13 = nl         */

        vbroadcastsd %xmm0, %ymm0             /* ymm0 = alpha     */
        vbroadcastsd %xmm1, %ymm1             /* ymm1 = beta      */

        movq    %rbx, %rdx
        shlq    $3, %rdx                      /* rdx = nj*8 (stride) */

        /* ================= STAGE 1: tmp = A*B, then *= alpha ========= */

        movq    %r9, %r12                     /* r12 = A row pointer  */
        movq    %r8, %r15                     /* r15 = tmp row pointer */
        movq    (%rsp), %rbp                  /* rbp = i counter      */
        testq   %rbp, %rbp
        jle     .L_stage2

.L_i1:
        /* --- zero one row of tmp --- */
        movq    %r15, %rdi
        movq    %rbx, %rax
        shrq    $2, %rax
        je      .L_z1_tail
        vxorpd  %ymm3, %ymm3, %ymm3
.L_z1_vec:
        vmovupd %ymm3, (%rdi)
        addq    $32, %rdi
        decq    %rax
        jne     .L_z1_vec
.L_z1_tail:
        movq    %rbx, %rax
        andq    $3, %rax
        je      .L_z1_done
        vxorpd  %xmm3, %xmm3, %xmm3
.L_z1_s:
        vmovsd  %xmm3, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .L_z1_s
.L_z1_done:

        /* --- k loop: tmp(i,:) += A(i,k) * B(k,:) --- */
        movq    72(%rsp), %r9                 /* r9 = B row pointer   */
        xorq    %rcx, %rcx                    /* rcx = k              */
.L_k1:
        cmpq    %r14, %rcx
        jge     .L_k1_end

        vmovsd  (%r12,%rcx,8), %xmm4          /* a = A(i,k)           */
        vbroadcastsd %xmm4, %ymm4

        movq    %r15, %rdi                    /* dst = tmp(i,:)       */
        movq    %r9, %rsi                     /* src = B(k,:)         */
        movq    %rbx, %rax
        shrq    $2, %rax
        je      .L_j1_tail
.L_j1_vec:
        vmovupd (%rdi), %ymm5
        vmovupd (%rsi), %ymm6
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm6, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rax
        jne     .L_j1_vec
.L_j1_tail:
        movq    %rbx, %rax
        andq    $3, %rax
        je      .L_j1_done
.L_j1_s:
        vmovsd  (%rdi), %xmm5
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rax
        jne     .L_j1_s
.L_j1_done:
        addq    %rdx, %r9                     /* next row of B        */
        incq    %rcx
        jmp     .L_k1
.L_k1_end:

        /* --- scale tmp row by alpha --- */
        movq    %r15, %rdi
        movq    %rbx, %rax
        shrq    $2, %rax
        je      .L_s1_tail
.L_s1_vec:
        vmovupd (%rdi), %ymm5
        vmulpd  %ymm0, %ymm5, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        decq    %rax
        jne     .L_s1_vec
.L_s1_tail:
        movq    %rbx, %rax
        andq    $3, %rax
        je      .L_s1_done
.L_s1_s:
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .L_s1_s
.L_s1_done:

        addq    %rdx, %r15                    /* next row of tmp      */
        movq    %r14, %rax
        shlq    $3, %rax
        addq    %rax, %r12                    /* next row of A        */
        decq    %rbp
        jne     .L_i1

        /* ================= STAGE 2: D = beta*D + tmp*C =============== */

.L_stage2:
        movq    (%rsp), %rbp                  /* rbp = i counter      */
        movq    8(%rsp), %r15                 /* r15 = tmp scan ptr   */
        movq    88(%rsp), %r12                /* r12 = D row pointer  */
        movq    %r13, %rdx
        shlq    $3, %rdx                      /* rdx = nl*8 (stride)  */
        testq   %rbp, %rbp
        jle     .L_done

.L_i2:
        /* --- scale one D row by beta --- */
        movq    %r12, %rdi
        movq    %r13, %rax
        shrq    $2, %rax
        je      .L_s2_tail
.L_s2_vec:
        vmovupd (%rdi), %ymm5
        vmulpd  %ymm1, %ymm5, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        decq    %rax
        jne     .L_s2_vec
.L_s2_tail:
        movq    %r13, %rax
        andq    $3, %rax
        je      .L_s2_done
.L_s2_s:
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .L_s2_s
.L_s2_done:

        /* --- j loop: D(i,:) += tmp(i,j) * C(j,:) --- */
        movq    80(%rsp), %r9                 /* r9 = C row pointer   */
        movq    %rbx, %r8                     /* r8 = j counter       */
.L_j2:
        testq   %r8, %r8
        jz      .L_j2_end

        vmovsd  (%r15), %xmm4                 /* b = tmp(i,j)         */
        vbroadcastsd %xmm4, %ymm4

        movq    %r12, %rdi                    /* dst = D(i,:)         */
        movq    %r9, %rsi                     /* src = C(j,:)         */
        movq    %r13, %rax
        shrq    $2, %rax
        je      .L_l2_tail
.L_l2_vec:
        vmovupd (%rdi), %ymm5
        vmovupd (%rsi), %ymm6
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm6, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rax
        jne     .L_l2_vec
.L_l2_tail:
        movq    %r13, %rax
        andq    $3, %rax
        je      .L_l2_done
.L_l2_s:
        vmovsd  (%rdi), %xmm5
        vmovsd  (%rsi), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rax
        jne     .L_l2_s
.L_l2_done:
        addq    $8, %r15                      /* next element of tmp  */
        addq    %rdx, %r9                     /* next row of C        */
        decq    %r8
        jne     .L_j2
.L_j2_end:
        addq    %rdx, %r12                    /* next row of D        */
        decq    %rbp
        jne     .L_i2

.L_done:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size mm2, .-mm2
