# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Computes:  D = beta*D + (alpha*(A*B))*C
#   tmp (ni x nj) is used to hold alpha*(A*B).
#
# Register assignment on entry (SysV):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B at +8, C at +16, D at +24 (relative to return address)

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    /* save callee-saved registers; keep tmp base on the stack */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r8                /* save tmp base pointer */

    mov  %rdi, %r12         /* r12 = ni (persistent) */
    mov  %rcx, %r15         /* r15 = nl (persistent) */
    mov  64(%rsp), %rbx     /* rbx = B   (stack arg 1) */
    mov  72(%rsp), %rbp     /* rbp = C   (stack arg 2) */
    mov  %xmm1, %xmm7       /* xmm7 = beta */
    mov  %r9,  %r11         /* r11 = current A element pointer */
    mov  %r8,  %r10         /* r10 = current tmp row base */
    mov  %r12, %rdi         /* rdi = i counter (phase 1) */

    vxorpd %ymm5, %ymm5, %ymm5    /* ymm5 / xmm5 = 0.0 */

/* ------------------------------------------------------------- */
/* Phase 1: tmp = alpha * (A * B)                                */
/*   per row i: zero tmp row, then for each k add A[i,k]*alpha   */
/*   times row k of B into the tmp row (4-wide AVX + remainder). */
/* ------------------------------------------------------------- */
.Li1:
    mov  %rbx, %r13         /* r13 = base of current B row (row k = 0) */

    /* zero the tmp row */
    mov  %r10, %r8
    mov  %rsi, %rcx
    shr  $2, %rcx
.Lzv:
    vmovupd %ymm5, (%r8)
    add  $32, %r8
    dec  %rcx
    jnz  .Lzv
    mov  %rsi, %rax
    and  $3, %rax
.Lzr:
    vmovsd %xmm5, (%r8)
    add  $8, %r8
    dec  %rax
    jnz  .Lzr

    mov  %rdx, %r14         /* r14 = k counter */
.Lk1:
    vmovsd (%r11), %xmm1    /* a = A[i,k] */
    vmulsd %xmm0, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = a*alpha (AVX2) */

    mov  %r10, %r8          /* r8 = tmp walk pointer */
    mov  %r13, %r9          /* r9 = B row walk pointer */

    /* vector part: 4 doubles at a time */
    mov  %rsi, %rcx
    shr  $2, %rcx
.Lv1:
    vmovupd (%r9), %ymm2
    vmovupd (%r8), %ymm3
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    add  $32, %r9
    add  $32, %r8
    dec  %rcx
    jnz  .Lv1

    /* scalar remainder */
    mov  %rsi, %rax
    and  $3, %rax
.Lr1:
    vmovsd (%r9), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r8), %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    add  $8, %r9
    add  $8, %r8
    dec  %rax
    jnz  .Lr1

    lea  (%r13,%rsi,8), %r13      /* advance B row base by nj*8 */
    add  $8, %r11                 /* advance A element pointer  */
    dec  %r14
    jnz  .Lk1

    lea  (%r10,%rsi,8), %r10      /* advance tmp row base by nj*8 */
    dec  %rdi
    jnz  .Li1

/* ------------------------------------------------------------- */
/* Phase 2: D = beta*D + tmp * C                                 */
/*   per row i: scale D row by beta, then for each j add         */
/*   tmp[i,j] * row j of C into the D row (4-wide + remainder).  */
/* ------------------------------------------------------------- */
    mov  80(%rsp), %rbx     /* rbx = D (stack arg 3) */
    mov  %rbx, %r10         /* r10 = current D row base */
    mov  %r12, %rdi         /* rdi = i counter (phase 2) */
    vbroadcastsd %xmm7, %ymm1     /* ymm1 / xmm1 = beta */

.Li2:
    mov  %rbp, %r14         /* r14 = base of current C row (row j = 0) */

    /* scale the D row by beta */
    mov  %r10, %r8
    mov  %r15, %rcx
    shr  $2, %rcx
.Lsv:
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    add  $32, %r8
    dec  %rcx
    jnz  .Lsv
    mov  %r15, %rax
    and  $3, %rax
.Lsr:
    vmulsd %xmm1, (%r8), %xmm2
    vmovsd %xmm2, (%r8)
    add  $8, %r8
    dec  %rax
    jnz  .Lsr

    mov  %rsi, %rbx         /* rbx = j counter */
.Lj2:
    vmovsd (%r11), %xmm2    /* t = tmp[i,j] (already alpha-scaled) */
    vbroadcastsd %xmm2, %ymm2     /* AVX2 */

    mov  %r10, %r8          /* r8 = D walk pointer */
    mov  %r14, %r9          /* r9 = C walk pointer */

    /* vector part: 4 doubles at a time */
    mov  %r15, %rcx
    shr  $2, %rcx
.Llv:
    vmovupd (%r9), %ymm3
    vmovupd (%r8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8)
    add  $32, %r9
    add  $32, %r8
    dec  %rcx
    jnz  .Llv

    /* scalar remainder */
    mov  %r15, %rax
    and  $3, %rax
.Llr:
    vmovsd (%r9), %xmm3
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd (%r8), %xmm3, %xmm3
    vmovsd %xmm3, (%r8)
    add  $8, %r9
    add  $8, %r8
    dec  %rax
    jnz  .Llr

    add  $8, %r11                 /* advance tmp element pointer */
    lea  (%r14,%r15,8), %r14      /* advance C row base by nl*8 */
    dec  %rbx
    jnz  .Lj2

    lea  (%r10,%r15,8), %r10      /* advance D row base by nl*8 */
    dec  %rdi
    jnz  .Li2

    vzeroupper
    add  $8, %rsp           /* discard saved tmp pointer */
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size mm2, .-mm2
