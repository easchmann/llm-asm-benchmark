/*
 * mm3.S -- G = (A*B)*(C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computed in three passes, all with one shared kernel:
 *   E = A*B   (A: ni x nk, B: nk x nj  ->  E: ni x nj)
 *   F = C*D   (C: nj x nm, D: nm x nl  ->  F: nj x nl)
 *   G = E*F   (E: ni x nj, F: nj x nl  ->  G: ni x nl)
 *
 * Kernel per pass (dst = X*Y; dst m x n, X m x k, Y k x n, row-major):
 *   for i in rows of X:
 *     for l in cols of X / rows of Y:
 *       a = X[i][l]
 *       if l == 0:  dst_row[j]   = a * Y[l][j]   (stores, no prior value read)
 *       else:       dst_row[j]  += a * Y[l][j]
 * The j-loop is vectorized 4 doubles at a time with AVX (unaligned ops),
 * remainder elements done scalars. All sizes are runtime values (>= 1).
 *
 * GNU assembler (AT&T syntax), System V AMD64 ABI, no external calls.
 * Instructions used: integer + SSE2-scalar/AVX only (no FMA, no AVX-512).
 */

    .text
    .p2align 4
    .globl mm3
    .type mm3,@function

mm3:
    endbr64
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $144,%rsp             /* three 6-qword "spec" slots (dst,X,Y,m,k,n) */

    /* Call arguments:
     *   ni=%rdi  nj=%rsi  nk=%rdx  nl=%rcx  nm=%r8  E=%r9
     * Stack args (after 6 pushes + 144 = 192 bytes below entry rsp):
     *   A=200(%rsp) B=208(%rsp) F=216(%rsp)
     *   C=224(%rsp) D=232(%rsp) G=240(%rsp)                       */

    /* spec0: dst=E, X=A (ni x nk), Y=B (nk x nj)  ->  E = A*B */
    mov  %r9,(%rsp)               /* dst = E                              */
    mov  200(%rsp),%rax
    mov  %rax,8(%rsp)             /* X = A                                */
    mov  208(%rsp),%rax
    mov  %rax,16(%rsp)            /* Y = B                                */
    mov  %rdi,24(%rsp)            /* m = ni                               */
    mov  %rdx,32(%rsp)            /* k = nk                               */
    mov  %rsi,40(%rsp)            /* n = nj                               */

    /* spec1: dst=F, X=C (nj x nm), Y=D (nm x nl)  ->  F = C*D */
    mov  216(%rsp),%rax
    mov  %rax,48(%rsp)            /* dst = F                              */
    mov  224(%rsp),%rax
    mov  %rax,56(%rsp)            /* X = C                                */
    mov  232(%rsp),%rax
    mov  %rax,64(%rsp)            /* Y = D                                */
    mov  %rsi,72(%rsp)            /* m = nj                               */
    mov  %r8,80(%rsp)             /* k = nm                               */
    mov  %rcx,88(%rsp)            /* n = nl                               */

    /* spec2: dst=G, X=E (ni x nj), Y=F (nj x nl)  ->  G = E*F */
    mov  240(%rsp),%rax
    mov  %rax,96(%rsp)            /* dst = G                              */
    mov  %r9,104(%rsp)            /* X = E                                */
    mov  216(%rsp),%rax
    mov  %rax,112(%rsp)           /* Y = F                                */
    mov  %rdi,120(%rsp)           /* m = ni                               */
    mov  %rsi,128(%rsp)           /* k = nj                               */
    mov  %rcx,136(%rsp)           /* n = nl                               */

    xor  %ebx,%ebx                /* rbx = byte offset of current spec    */

.Lspec_loop:
    mov  (%rsp,%rbx,1),%rdi       /* dst (m x n)                          */
    mov  8(%rsp,%rbx,1),%rsi      /* X (m x k)                            */
    mov  16(%rsp,%rbx,1),%rdx     /* Y (k x n)                            */
    mov  24(%rsp,%rbx,1),%r12     /* m                                    */
    mov  32(%rsp,%rbx,1),%r13     /* k                                    */
    mov  40(%rsp,%rbx,1),%r14     /* n                                    */

    /* ---------------- dst[i][j] = sum_l X[i][l] * Y[l][j] ------------- */
    xor  %r10,%r10                /* i = 0                                */
.Lmm_i:
    cmp  %r12,%r10
    jge  .Lmm_i_end
    mov  %r10,%rax
    imul %r13,%rax                /* i * k                                */
    lea  (%rsi,%rax,8),%r11       /* &X[i][0]  (row of X)                 */
    mov  %r10,%rax
    imul %r14,%rax                /* i * n                                */
    lea  (%rdi,%rax,8),%r15       /* &dst[i][0]                           */
    xor  %r9,%r9                  /* l = 0                                */
.Lmm_l:
    cmp  %r13,%r9
    jge  .Lmm_l_end
    vbroadcastsd (%r11,%r9,8),%ymm0   /* ymm0 = {a,a,a,a}, a = X[i][l]    */
    mov  %r9,%rax
    imul %r14,%rax                /* l * n                                */
    lea  (%rdx,%rax,8),%r8        /* &Y[l][0]  (row l of Y)               */
    mov  %r15,%rax                /* rax walks dst row i                  */
    test %r9,%r9
    jnz  .Lmm_acc

    /* first reduction term: dst_row[.] = a * Y[l][.]  (plain stores) */
    mov  %r14,%rcx
    shr  $2,%rcx
    jz   .Lmm_s_tail
.Lmm_s4:
    vmulpd (%r8),%ymm0,%ymm2
    vmovupd %ymm2,(%rax)
    add  $32,%rax
    add  $32,%r8
    dec  %rcx
    jnz  .Lmm_s4
.Lmm_s_tail:
    mov  %r14,%rcx
    and  $3,%rcx
    jz   .Lmm_l_next
.Lmm_s1:
    vmovsd (%r8),%xmm2
    vmulsd %xmm0,%xmm2,%xmm2
    vmovsd %xmm2,(%rax)
    add  $8,%rax
    add  $8,%r8
    dec  %rcx
    jnz  .Lmm_s1
    jmp  .Lmm_l_next

    /* remaining terms: dst_row[.] += a * Y[l][.]  (read-modify-write) */
.Lmm_acc:
    mov  %r14,%rcx
    shr  $2,%rcx
    jz   .Lmm_a_tail
.Lmm_a4:
    vmovupd (%rax),%ymm1
    vmulpd (%r8),%ymm0,%ymm2
    vaddpd %ymm2,%ymm1,%ymm1
    vmovupd %ymm1,(%rax)
    add  $32,%rax
    add  $32,%r8
    dec  %rcx
    jnz  .Lmm_a4
.Lmm_a_tail:
    mov  %r14,%rcx
    and  $3,%rcx
    jz   .Lmm_l_next
.Lmm_a1:
    vmovsd (%rax),%xmm1
    vmovsd (%r8),%xmm2
    vmulsd %xmm0,%xmm2,%xmm2
    vaddsd %xmm2,%xmm1,%xmm1
    vmovsd %xmm1,(%rax)
    add  $8,%rax
    add  $8,%r8
    dec  %rcx
    jnz  .Lmm_a1

.Lmm_l_next:
    add  $1,%r9
    cmp  %r13,%r9
    jl   .Lmm_l
.Lmm_l_end:
    add  $1,%r10
    cmp  %r12,%r10
    jl   .Lmm_i
.Lmm_i_end:
    add  $48,%rbx
    cmp  $144,%rbx
    jl   .Lspec_loop

    add  $144,%rsp
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size mm3,.-mm3
    .section .note.GNU-stack,"",@progbits
