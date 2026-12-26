/* -------------------------------------------------------------------------
   void mm2(long ni, long nj, long nk, long nl,
            double alpha, double beta,
            double *tmp, const double *A, const double *B,
            const double *C, double *D)

   Row-major:
        A : ni x nk      B : nk x nj      C : nj x nl
     tmp  : ni x nj      D : ni x nl (in/out)

   tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
   D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
   -------------------------------------------------------------------------
   Calling convention: rdi=ni, rsi=nj, rdx=nk, rcx=nl,
                       xmm0=alpha, xmm1=beta, r8=tmp, r9=A,
                       stack: B, C, D (7th, 8th, 9th integer arguments).

   After 6 callee-saved pushes (48 bytes):
                       56(%rsp)=B, 64(%rsp)=C, 72(%rsp)=D.

   Registers:
     rdi  = ni                 rsi = nj                rdx = nk       rcx = nl
     r8   = tmp base           r10 = B base            r11 = C base   r12 = D base
     r9   = row length of the vector part (nj&~3 in phase 1, nl&~3 in phase 2)
     rbx  = row index i
     r13  = pointer to row i of tmp
     r14  = pointer to row i of A   (phase 1) / to row i of D (phase 2)
     r15  = pointer to row k of B   (phase 1) / to row j of C (phase 2)
     rbp  = k (phase 1) / j (phase 2)
     rax  = j (phase 1) / l (phase 2)
     ymm2 = broadcast scalar        ymm3 = broadcast beta
     ymm4 = zero vector (phase 1)   ymm5 = temporary
   ------------------------------------------------------------------------- */

    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10              /* r10 = B */
    movq 64(%rsp), %r11              /* r11 = C */
    movq 72(%rsp), %r12              /* r12 = D */

    /* ================= phase 1 : tmp = alpha * A * B ================= */
    movq %r9, %r14                   /* r14 = &A[i][0]           */
    movq %rsi, %r9
    andq $-4, %r9                    /* r9 = nj & ~3             */
    movq %r8, %r13                   /* r13 = &tmp[i][0]         */
    vxorpd %ymm4, %ymm4, %ymm4       /* ymm4 = 0.0               */
    xorq %rbx, %rbx                  /* i = 0                    */

.Li1:
    cmpq %rdi, %rbx
    jae .Lphase2

    /* ---- clear the tmp row (its incoming contents are undefined) ---- */
    xorq %rax, %rax
.Lz_v:
    cmpq %r9, %rax
    jae .Lz_s
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lz_v
.Lz_s:
    cmpq %rsi, %rax
    jae .Lz_done
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .Lz_s
.Lz_done:

    xorq %rbp, %rbp                  /* k = 0                    */
    movq %r10, %r15                  /* r15 = &B[k][0]           */
.Lk1:
    cmpq %rdx, %rbp
    jae .Lk1_done

    /* s = alpha * A[i][k] , then broadcast it over the four lanes */
    vmulsd (%r14,%rbp,8), %xmm0, %xmm2
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2    /* ymm2 = s,s,s,s     */

    /* ---- tmp[i][j] += s * B[k][j] ---- */
    xorq %rax, %rax
.Lj1_v:
    cmpq %r9, %rax
    jae .Lj1_s
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd (%r13,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lj1_v
.Lj1_s:
    cmpq %rsi, %rax
    jae .Lj1_done
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd (%r13,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .Lj1_s
.Lj1_done:

    incq %rbp
    leaq (%r15,%rsi,8), %r15         /* next row of B            */
    jmp .Lk1

.Lk1_done:
    incq %rbx
    leaq (%r13,%rsi,8), %r13         /* next row of tmp          */
    leaq (%r14,%rdx,8), %r14         /* next row of A            */
    jmp .Li1

    /* ================= phase 2 : D = beta * D + tmp * C ================= */
.Lphase2:
    movq %rcx, %r9
    andq $-4, %r9                    /* r9 = nl & ~3             */
    vmovddup %xmm1, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3     /* ymm3 = beta,beta,beta,beta */
    movq %r8, %r13                   /* r13 = &tmp[i][0]         */
    movq %r12, %r14                  /* r14 = &D[i][0]           */
    xorq %rbx, %rbx                  /* i = 0                    */

.Li2:
    cmpq %rdi, %rbx
    jae .Ldone

    /* ---- D[i][l] *= beta ---- */
    xorq %rax, %rax
.Lsc_v:
    cmpq %r9, %rax
    jae .Lsc_s
    vmulpd %ymm3, (%r14,%rax,8), %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lsc_v
.Lsc_s:
    cmpq %rcx, %rax
    jae .Lsc_done
    vmulsd %xmm1, (%r14,%rax,8), %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .Lsc_s
.Lsc_done:

    xorq %rbp, %rbp                  /* j = 0  (tmp column / C row) */
    movq %r11, %r15                  /* r15 = &C[j][0]           */
.Lk2:
    cmpq %rsi, %rbp
    jae .Lk2_done

    /* broadcast tmp[i][j] */
    vbroadcastsd (%r13,%rbp,8), %ymm2

    /* ---- D[i][l] += tmp[i][j] * C[j][l] ---- */
    xorq %rax, %rax                  /* l = 0 */
.Ll2_v:
    cmpq %r9, %rax
    jae .Ll2_s
    vmulpd (%r15,%rax,8), %ymm2, %ymm5
    vaddpd (%r14,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .Ll2_v
.Ll2_s:
    cmpq %rcx, %rax
    jae .Ll2_done
    vmulsd (%r15,%rax,8), %xmm2, %xmm5
    vaddsd (%r14,%rax,8), %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .Ll2_s
.Ll2_done:

    incq %rbp
    leaq (%r15,%rcx,8), %r15         /* next row of C            */
    jmp .Lk2

.Lk2_done:
    incq %rbx
    leaq (%r13,%rsi,8), %r13         /* next row of tmp          */
    leaq (%r14,%rcx,8), %r14         /* next row of D            */
    jmp .Li2

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
