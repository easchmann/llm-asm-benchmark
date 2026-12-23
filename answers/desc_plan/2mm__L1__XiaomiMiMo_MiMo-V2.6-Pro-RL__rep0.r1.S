/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * x86-64, GNU assembler (AT&T), System V ABI, SSE2/AVX/AVX2 only, no calls.
 *
 * Fixes versus the plan / previous version:
 *  - %r8 (row stride of the shared-loop operand) must be rebuilt as nj*8 at
 *    the top of EVERY row: pass 2 reuses %r8 as nl*8, so leaving it stale
 *    made rows i >= 1 walk B with the wrong stride.  Same for pass 2, which
 *    now refreshes it each row.
 *  - alpha/beta for the scalar tails come from the low lanes of %ymm3/%ymm4
 *    (broadcast copies), since %ymm0/%ymm1 are the accumulators.
 */

        .text
        .p2align 4
        .globl mm2
        .type mm2, @function
mm2:
        /* entry: rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta
         *        r8=tmp r9=A    8(rsp)=B 16(rsp)=C 24(rsp)=D (0(rsp)=ret)   */
        pushq %rbx
        pushq %r12
        pushq %r13
        pushq %r14
        pushq %r15
        /* after 5 pushes: 48(rsp)=B  56(rsp)=C  64(rsp)=D                    */

        movq %rdi, %r15              /* rows left (ni)                       */
        movq %rsi, %r12              /* nj                                   */
        movq %rdx, %r13              /* nk                                   */
        movq %rcx, %r14              /* nl                                   */
        movq %r8,  %r10              /* &tmp[i][0], walking row pointer      */
        movq %r9,  %rbx              /* &A[i][0],  walking row pointer       */
        movq 64(%rsp), %r11          /* &D[i][0],  walking row pointer       */

        /* ymm3 = {alpha,alpha,alpha,alpha}, ymm4 = {beta,beta,beta,beta}
         * low lanes keep scalar alpha / beta as well                          */
        vmovddup %xmm0, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3
        vmovddup %xmm1, %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4

        testq %r15, %r15
        jz .Lend

/* ============================== row loop ================================= */
.Lrow:
        /* ---- pass 1:  tmp[i][*] = alpha * sum_k A[i][k] * B[k][*] --------- */
        movq %r12, %r8
        shlq $3, %r8                 /* r8 = nj*8 = row stride of B.  This is
                                      * recomputed for every row because
                                      * pass 2 clobbers r8 with nl*8.        */
        movq 48(%rsp), %rsi          /* B column-block base                  */
        movq %r10, %rdi              /* tmp column-block base                */
        movq %r12, %rax              /* columns still to do                  */

.Lp1_cols:
        cmpq $8, %rax
        jl .Lp1_by4

        /* 8 columns per shared-loop iteration: two accumulators              */
        vxorpd %ymm0, %ymm0, %ymm0
        vxorpd %ymm5, %ymm5, %ymm5
        movq %rsi, %rcx              /* &B[k][j0]                            */
        movq %rbx, %rdx              /* &A[i][k]                             */
        movq %r13, %r9               /* k counter = nk                       */
.Lp1_k8:
        vbroadcastsd (%rdx), %ymm2
        vmulpd (%rcx), %ymm2, %ymm1
        vmulpd 32(%rcx), %ymm2, %ymm6
        vaddpd %ymm1, %ymm0, %ymm0
        vaddpd %ymm6, %ymm5, %ymm5
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp1_k8
        vmulpd %ymm3, %ymm0, %ymm0
        vmulpd %ymm3, %ymm5, %ymm5
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm5, 32(%rdi)
        addq $64, %rsi
        addq $64, %rdi
        subq $8, %rax
        jmp .Lp1_cols

.Lp1_by4:
        cmpq $4, %rax
        jl .Lp1_tail

        vxorpd %ymm0, %ymm0, %ymm0
        movq %rsi, %rcx
        movq %rbx, %rdx
        movq %r13, %r9
.Lp1_k4:
        vbroadcastsd (%rdx), %ymm2
        vmulpd (%rcx), %ymm2, %ymm1
        vaddpd %ymm1, %ymm0, %ymm0
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp1_k4
        vmulpd %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq $32, %rsi
        addq $32, %rdi
        subq $4, %rax
        jmp .Lp1_cols

.Lp1_tail:
        /* rax = nj & 3 : one 2-element block and / or one scalar block       */
        testb $2, %al
        je .Lp1_t1
        vxorpd %xmm10, %xmm10, %xmm10
        movq %rsi, %rcx
        movq %rbx, %rdx
        movq %r13, %r9
.Lp1_k2:
        vmovddup (%rdx), %xmm12      /* {A,A}                                */
        vmulpd (%rcx), %xmm12, %xmm11
        vaddpd %xmm11, %xmm10, %xmm10
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp1_k2
        vmulpd %xmm3, %xmm10, %xmm10 /* xmm3 low = {alpha,alpha}             */
        vmovupd %xmm10, (%rdi)
        addq $16, %rsi
        addq $16, %rdi
.Lp1_t1:
        testb $1, %al
        je .Lp1_done
        vxorpd %xmm13, %xmm13, %xmm13
        movq %rsi, %rcx
        movq %rbx, %rdx
        movq %r13, %r9
.Lp1_k1:
        vmovsd (%rdx), %xmm14
        vmulsd (%rcx), %xmm14, %xmm14
        vaddsd %xmm14, %xmm13, %xmm13
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp1_k1
        vmulsd %xmm3, %xmm13, %xmm13 /* scalar alpha from xmm3 lane 0        */
        vmovsd %xmm13, (%rdi)
.Lp1_done:

        /* ---- pass 2:  D[i][*] = beta*D[i][*] + sum_m tmp[i][m]*C[m][*] ---- */
        movq %r14, %r8
        shlq $3, %r8                 /* r8 = nl*8 = row stride of C          */
        movq 56(%rsp), %rdi          /* C column-block base                  */
        movq %r11, %rsi              /* D column-block base                  */
        movq %r14, %rax              /* columns still to do                  */

.Lp2_cols:
        cmpq $8, %rax
        jl .Lp2_by4

        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm5
        vmulpd %ymm4, %ymm0, %ymm0   /* beta * D                             */
        vmulpd %ymm4, %ymm5, %ymm5
        movq %rdi, %rcx              /* &C[m][j0]                            */
        movq %r10, %rdx              /* &tmp[i][m]                           */
        movq %r12, %r9               /* m counter = nj                       */
.Lp2_m8:
        vbroadcastsd (%rdx), %ymm2
        vmulpd (%rcx), %ymm2, %ymm1
        vmulpd 32(%rcx), %ymm2, %ymm6
        vaddpd %ymm1, %ymm0, %ymm0
        vaddpd %ymm6, %ymm5, %ymm5
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp2_m8
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm5, 32(%rsi)
        addq $64, %rdi
        addq $64, %rsi
        subq $8, %rax
        jmp .Lp2_cols

.Lp2_by4:
        cmpq $4, %rax
        jl .Lp2_tail

        vmovupd (%rsi), %ymm0
        vmulpd %ymm4, %ymm0, %ymm0
        movq %rdi, %rcx
        movq %r10, %rdx
        movq %r12, %r9
.Lp2_m4:
        vbroadcastsd (%rdx), %ymm2
        vmulpd (%rcx), %ymm2, %ymm1
        vaddpd %ymm1, %ymm0, %ymm0
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp2_m4
        vmovupd %ymm0, (%rsi)
        addq $32, %rdi
        addq $32, %rsi
        subq $4, %rax
        jmp .Lp2_cols

.Lp2_tail:
        testb $2, %al
        je .Lp2_t1
        vmovupd (%rsi), %xmm10
        vmulpd %xmm4, %xmm10, %xmm10 /* xmm4 low = {beta,beta}               */
        movq %rdi, %rcx
        movq %r10, %rdx
        movq %r12, %r9
.Lp2_m2:
        vmovddup (%rdx), %xmm12
        vmulpd (%rcx), %xmm12, %xmm11
        vaddpd %xmm11, %xmm10, %xmm10
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp2_m2
        vmovupd %xmm10, (%rsi)
        addq $16, %rdi
        addq $16, %rsi
.Lp2_t1:
        testb $1, %al
        je .Lp2_done
        vmovsd (%rsi), %xmm13
        vmulsd %xmm4, %xmm13, %xmm13 /* scalar beta from xmm4 lane 0         */
        movq %rdi, %rcx
        movq %r10, %rdx
        movq %r12, %r9
.Lp2_m1:
        vmovsd (%rdx), %xmm14
        vmulsd (%rcx), %xmm14, %xmm14
        vaddsd %xmm14, %xmm13, %xmm13
        addq $8, %rdx
        addq %r8, %rcx
        decq %r9
        jne .Lp2_m1
        vmovsd %xmm13, (%rsi)
.Lp2_done:

        /* next row: advance the walking row pointers                          */
        leaq (%rbx, %r13, 8), %rbx   /* sA = nk*8                            */
        leaq (%r10, %r12, 8), %r10   /* sT = nj*8                            */
        leaq (%r11, %r14, 8), %r11   /* sD = nl*8                            */
        decq %r15
        jne .Lrow

/* ============================== epilogue ================================= */
.Lend:
        vzeroupper
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        ret
        .size mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
