# mm3 - compute G = (A*B) * (C*D)
#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# A: ni x nk    B: nk x nj    E := A*B   (ni x nj)
# C: nj x nm    D: nm x nl    F := C*D   (nj x nl)
# G := E*F      (ni x nl)
#
# All matrices row-major.  Uses E and F as scratch for the two
# intermediate products.  AVX (no AVX-512), AT&T syntax, SysV ABI.

    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
       stack: A=56(%rsp) B=64(%rsp) F=72(%rsp) C=80(%rsp)
              D=88(%rsp) G=96(%rsp)                       */

    movq %rdi, %r13                /* ni                                  */
    movq 56(%rsp), %r10            /* r10 = A                             */
    movq 64(%rsp), %r11            /* r11 = B                             */
    movq %r9,  %rbp                /* rbp = current E row                 */
    movq %r10, %r14                /* r14 = current A row                 */
    xorl %ebx, %ebx                /* i = 0                               */

/* ---------------- Phase 1: E = A*B ---------------- */
.Lp1_i:
    /* zero E row [rbp, rbp + nj*8) */
    movq %rsi, %rax
    movq %rbp, %r15
    vpxor %xmm0, %xmm0, %xmm0
.Lp1_zv:
    cmpq $4, %rax
    jb .Lp1_zs
    vmovups %ymm0, (%r15)
    addq $32, %r15
    subq $4, %rax
    jmp .Lp1_zv
.Lp1_zs:
    testq %rax, %rax
    jz .Lp1_zd
    vmovsd %xmm0, (%r15)
    addq $8, %r15
    subq $1, %rax
    jmp .Lp1_zs
.Lp1_zd:
    movq %r11, %rdi                /* rdi = B row k                       */
    xorl %r12d, %r12d              /* k = 0                               */
.Lp1_k:
    cmpq %rdx, %r12                /* k < nk ?                            */
    jge .Lp1_kd
    vbroadcastsd (%r14,%r12,8), %ymm3   /* t = A[i][k]                    */
    xorl %eax, %eax                /* j = 0                               */
    movq %rsi, %r15
    subq $3, %r15                  /* vector limit = nj-3                 */
.Lp1_jv:
    cmpq %r15, %rax
    jge .Lp1_js
    vmovups (%rdi,%rax,8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd (%rbp,%rax,8), %ymm1, %ymm1
    vmovups %ymm1, (%rbp,%rax,8)
    addq $4, %rax
    jmp .Lp1_jv
.Lp1_js:
    cmpq %rsi, %rax
    jge .Lp1_jd
    vmovsd (%rdi,%rax,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rbp,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rax,8)
    incq %rax
    jmp .Lp1_js
.Lp1_jd:
    incq %r12
    leaq (%rdi,%rsi,8), %rdi       /* next B row                          */
    jmp .Lp1_k
.Lp1_kd:
    leaq (%rbp,%rsi,8), %rbp       /* next E row                          */
    leaq (%r14,%rdx,8), %r14       /* next A row                          */
    incq %rbx
    cmpq %r13, %rbx
    jl .Lp1_i

/* ---------------- Phase 2: F = C*D ---------------- */
    /* rsi=nj (i limit)  rcx=nl (j limit/stride)  r8=nm (k limit)        */
    movq 80(%rsp), %r10            /* r10 = C                             */
    movq 88(%rsp), %r11            /* r11 = D                             */
    movq 72(%rsp), %rdx            /* rdx = F (kept for phase 3)          */
    movq %rdx, %rbp                /* rbp = current F row                 */
    movq %r10, %r14                /* r14 = current C row                 */
    xorl %ebx, %ebx                /* i = 0                               */
.Lp2_i:
    /* zero F row [rbp, rbp + nl*8) */
    movq %rcx, %rax
    movq %rbp, %r15
    vpxor %xmm0, %xmm0, %xmm0
.Lp2_zv:
    cmpq $4, %rax
    jb .Lp2_zs
    vmovups %ymm0, (%r15)
    addq $32, %r15
    subq $4, %rax
    jmp .Lp2_zv
.Lp2_zs:
    testq %rax, %rax
    jz .Lp2_zd
    vmovsd %xmm0, (%r15)
    addq $8, %r15
    subq $1, %rax
    jmp .Lp2_zs
.Lp2_zd:
    movq %r11, %rdi                /* rdi = D row k                       */
    xorl %r12d, %r12d              /* k = 0                               */
.Lp2_k:
    cmpq %r8, %r12                 /* k < nm ?                            */
    jge .Lp2_kd
    vbroadcastsd (%r14,%r12,8), %ymm3   /* t = C[i][k]                    */
    xorl %eax, %eax                /* j = 0                               */
    movq %rcx, %r15
    subq $3, %r15                  /* vector limit = nl-3                 */
.Lp2_jv:
    cmpq %r15, %rax
    jge .Lp2_js
    vmovups (%rdi,%rax,8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd (%rbp,%rax,8), %ymm1, %ymm1
    vmovups %ymm1, (%rbp,%rax,8)
    addq $4, %rax
    jmp .Lp2_jv
.Lp2_js:
    cmpq %rcx, %rax
    jge .Lp2_jd
    vmovsd (%rdi,%rax,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rbp,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rax,8)
    incq %rax
    jmp .Lp2_js
.Lp2_jd:
    incq %r12
    leaq (%rdi,%rcx,8), %rdi       /* next D row                          */
    jmp .Lp2_k
.Lp2_kd:
    leaq (%rbp,%rcx,8), %rbp       /* next F row                          */
    leaq (%r14,%r8,8), %r14        /* next C row                          */
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lp2_i

/* ---------------- Phase 3: G = E*F ---------------- */
    /* r13=ni (i limit)  rcx=nl (j limit/stride)  rsi=nj (k limit)       */
    /* r9 still holds E base, rdx still holds F base                     */
    movq 96(%rsp), %r10            /* r10 = G                             */
    movq %r10, %rbp                /* rbp = current G row                 */
    movq %r9, %r14                 /* r14 = current E row                 */
    xorl %ebx, %ebx                /* i = 0                               */
.Lp3_i:
    /* zero G row [rbp, rbp + nl*8) */
    movq %rcx, %rax
    movq %rbp, %r15
    vpxor %xmm0, %xmm0, %xmm0
.Lp3_zv:
    cmpq $4, %rax
    jb .Lp3_zs
    vmovups %ymm0, (%r15)
    addq $32, %r15
    subq $4, %rax
    jmp .Lp3_zv
.Lp3_zs:
    testq %rax, %rax
    jz .Lp3_zd
    vmovsd %xmm0, (%r15)
    addq $8, %r15
    subq $1, %rax
    jmp .Lp3_zs
.Lp3_zd:
    movq %rdx, %rdi                /* rdi = F row k                       */
    xorl %r12d, %r12d              /* k = 0                               */
.Lp3_k:
    cmpq %rsi, %r12                /* k < nj ?                            */
    jge .Lp3_kd
    vbroadcastsd (%r14,%r12,8), %ymm3   /* t = E[i][k]                    */
    xorl %eax, %eax                /* j = 0                               */
    movq %rcx, %r15
    subq $3, %r15                  /* vector limit = nl-3                 */
.Lp3_jv:
    cmpq %r15, %rax
    jge .Lp3_js
    vmovups (%rdi,%rax,8), %ymm1
    vmulpd %ymm3, %ymm1, %ymm1
    vaddpd (%rbp,%rax,8), %ymm1, %ymm1
    vmovups %ymm1, (%rbp,%rax,8)
    addq $4, %rax
    jmp .Lp3_jv
.Lp3_js:
    cmpq %rcx, %rax
    jge .Lp3_jd
    vmovsd (%rdi,%rax,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rbp,%rax,8), %xmm1, %xmm1
    vmovsd %xmm1, (%rbp,%rax,8)
    incq %rax
    jmp .Lp3_js
.Lp3_jd:
    incq %r12
    leaq (%rdi,%rcx,8), %rdi       /* next F row                          */
    jmp .Lp3_k
.Lp3_kd:
    leaq (%rbp,%rcx,8), %rbp       /* next G row                          */
    leaq (%r14,%rsi,8), %r14       /* next E row                          */
    incq %rbx
    cmpq %r13, %rbx
    jl .Lp3_i

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3
