# ---------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# tmp = alpha * (A*B)       A: ni x nk, B: nk x nj  ->  tmp: ni x nj
# D   = beta*D + tmp*C      C: nj x nl              ->  D:   ni x nl, in place
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX (plus the two AVX2 vbroadcastsd-from-register forms). No FMA,
# no calls, all sizes fully runtime-parameterized.
#
# Entry state (System V):
#   rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
#   stack args: 8(%rsp)=B 16(%rsp)=C 24(%rsp)=D
#
# Invariant in every inner j loop: the pointer compared against the loop
# bound is the same pointer the bound was computed from (rdi vs bounds
# derived from rdi's row). The destination pointer (rcx) receives exactly
# the same increments as rdi, so (rcx - dst_row_start) == (rdi - src_row_start)
# always holds and both stay inside their own equal-length rows.
# (The previous version compared the D pointer against bounds derived from
# the C row, which is only valid if C and D happened to be consistently
# offset -- that was the bug.)
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp                      /* rbp = tmp base (kept across phases) */
    push %r12
    push %r13
    push %r14
    push %r15
    push %rcx                      /* save nl                             */
    push %rdi                      /* save ni                             */
    /* 8 pushes: return addr at 64(%rsp); B at 72, C at 80, D at 88       */

    mov 72(%rsp), %r10             /* r10 = B                             */
    mov %r8, %rbp                  /* rbp = tmp base                      */

    vmovapd %xmm1, %xmm15          /* xmm15 = beta                        */
    vbroadcastsd %xmm0, %ymm13     /* ymm13 = {alpha,alpha,alpha,alpha}   */

    mov %rsi, %rbx                 /* rbx = nj                            */
    shl $3, %rsi                   /* rsi = 8*nj : row stride of B, tmp   */
    mov %rdx, %r12                 /* r12 = nk                            */
    mov %rdx, %r15
    shl $3, %r15                   /* r15 = 8*nk : row stride of A        */
    mov %rdi, %r13                 /* r13 = row counter, phase 1 (ni)     */

    vxorpd %ymm7, %ymm7, %ymm7     /* ymm7 = 0.0 x4                       */

/* ------------------- phase 1: tmp = alpha * (A*B) -------------------- */
.Lp1_row:
    /* zero tmp row [r8, r8 + rsi) */
    lea (%r8,%rsi), %r11           /* row end                             */
    lea -32(%r11), %r14
    mov %r8, %rdi
.Lp1_zv:
    cmp %r14, %rdi
    ja .Lp1_zt
    vmovupd %ymm7, (%rdi)
    add $32, %rdi
    jmp .Lp1_zv
.Lp1_zt:
    cmp %r11, %rdi
    jae .Lp1_zd
    vmovsd %xmm7, (%rdi)
    add $8, %rdi
    jmp .Lp1_zt
.Lp1_zd:
    /* for k = 0..nk-1: tmp_row[i][j] += (alpha*A[i][k]) * B[k][j]        */
    mov %r9, %rax                  /* rax = &A[i][k]                      */
    mov %r10, %rdi                 /* rdi = &B[k][0], k = 0               */
    mov %r12, %rdx                 /* k counter = nk                      */
.Lp1_k:
    vbroadcastsd (%rax), %ymm1     /* {A[i][k]} x4                        */
    vmulpd %ymm13, %ymm1, %ymm1    /* a = alpha*A[i][k] in every lane     */
    lea (%rdi,%rsi), %r11          /* end of B row k  (bound for rdi)     */
    lea -32(%r11), %r14
    mov %r8, %rcx                  /* rcx = &tmp[i][0] (lockstep w/ rdi)  */
.Lp1_jv:
    cmp %r14, %rdi
    ja .Lp1_jt
    vmovupd (%rcx), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3     /* a * B[k][j..j+3]                    */
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    add $32, %rdi
    add $32, %rcx
    jmp .Lp1_jv
.Lp1_jt:                           /* remainder: 0..3 doubles             */
    cmp %r11, %rdi
    jae .Lp1_kd
    vmovsd (%rcx), %xmm2
    vmovsd (%rdi), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add $8, %rdi
    add $8, %rcx
    jmp .Lp1_jt
.Lp1_kd:
    add $8, %rax                   /* next A element                      */
    /* rdi == end of B row k == start of B row k+1                        */
    dec %rdx
    jnz .Lp1_k

    add %rsi, %r8                  /* next tmp row                        */
    add %r15, %r9                  /* next A row                          */
    dec %r13
    jnz .Lp1_row

/* ---------------- phase 2: D = beta*D + tmp*C ------------------------- */
.Lp2:
    pop %r13                       /* r13 = ni                            */
    pop %rsi                       /* rsi = nl (raw)                      */
    shl $3, %rsi                   /* rsi = 8*nl : row stride of C, D     */
    mov %rbx, %r12                 /* r12 = nj                            */
    mov %rbx, %r15
    shl $3, %r15                   /* r15 = 8*nj : row stride of tmp      */
    mov %rbp, %r8                  /* r8 = tmp base                       */
    mov 64(%rsp), %r10             /* r10 = C   (rsp now 48 below entry)  */
    mov 72(%rsp), %r9              /* r9  = D                             */
    vbroadcastsd %xmm15, %ymm12    /* ymm12 = {beta} x4                   */

.Lp2_row:
    /* scale D row [r9, r9 + rsi) by beta */
    mov %r9, %rdi
    lea (%r9,%rsi), %r11           /* D row end (bound from D's own row)  */
    lea -32(%r11), %rbp
.Lp2_sv:
    cmp %rbp, %rdi
    ja .Lp2_st
    vmovupd (%rdi), %ymm2
    vmulpd %ymm12, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    add $32, %rdi
    jmp .Lp2_sv
.Lp2_st:
    cmp %r11, %rdi
    jae .Lp2_sd
    vmovsd (%rdi), %xmm2
    vmulsd %xmm12, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    add $8, %rdi
    jmp .Lp2_st
.Lp2_sd:
    /* for k = 0..nj-1: D_row[i][j] += tmp[i][k] * C[k][j]                */
    mov %r8, %r14                  /* r14 = &tmp[i][k]                    */
    mov %r10, %rdi                 /* rdi = &C[k][0], k = 0               */
    mov %r12, %rdx                 /* k counter = nj                      */
.Lp2_k:
    vbroadcastsd (%r14), %ymm1     /* {tmp[i][k]} x4                      */
    lea (%rdi,%rsi), %r11          /* end of C row k  (bound for rdi)     */
    lea -32(%r11), %rbp
    mov %r9, %rcx                  /* rcx = &D[i][0] (lockstep w/ rdi)    */
.Lp2_jv:
    cmp %rbp, %rdi                 /* FIX: test rdi (C ptr), not rcx      */
    ja .Lp2_jt
    vmovupd (%rdi), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2     /* tmp[i][k] * C[k][j..j+3]            */
    vmovupd (%rcx), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    add $32, %rdi
    add $32, %rcx
    jmp .Lp2_jv
.Lp2_jt:                           /* remainder: 0..3 doubles             */
    cmp %r11, %rdi                 /* FIX: test rdi (C ptr), not rcx      */
    jae .Lp2_kd
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd (%rcx), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx)
    add $8, %rdi
    add $8, %rcx
    jmp .Lp2_jt
.Lp2_kd:
    add $8, %r14                   /* next tmp element                    */
    /* rdi == end of C row k == start of C row k+1                        */
    dec %rdx
    jnz .Lp2_k

    add %r15, %r8                  /* next tmp row                        */
    add %rsi, %r9                  /* next D row                          */
    dec %r13
    jnz .Lp2_row

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
