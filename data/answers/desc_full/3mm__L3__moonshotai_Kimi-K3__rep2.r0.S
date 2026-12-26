/* mm3: G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * SysV AMD64: ni=rdi, nj=rsi, nk=rdx, nl=rcx, nm=r8, E=r9;
 *             A, B, F, C, D, G on the stack.
 *
 * Strategy: three matrix multiplies, each computed with an
 * i-k-j loop whose inner j loop is vectorized with AVX (4 doubles),
 * with a scalar remainder for columns not divisible by 4.
 */

    .text
    .globl mm3
    .type mm3, @function

/* Generic matrix multiply:
 *   OUT(m x n) = X(m x k) * Y(k x n), all row-major.
 * Inputs when invoked:  X = %rdi, Y = %rsi, OUT = %rdx
 *   mreg, nreg, kreg: registers holding m, n, k
 * Clobbers: %rax, %rcx, %r8, %r9, %r10, %r11, %ymm0-%ymm2
 * Preserves: %rdi, %rsi, %rdx and all callee-saved registers.
 */
.macro MM mreg, nreg, kreg
    mov \nreg, %rax
    and $-4, %rax
    mov %rax, -8(%rsp)          /* n4 = n rounded down to multiple of 4 (red zone) */
    vxorpd %ymm0, %ymm0, %ymm0  /* zero vector */

    xor %ecx, %ecx              /* i = 0 */
.Lmm_i\@:
    /* r8 = &X[i][0] = X + i*k*8 */
    mov \kreg, %rax
    imul %rcx, %rax
    lea (%rdi,%rax,8), %r8
    /* r9 = &OUT[i][0] = OUT + i*n*8 */
    mov \nreg, %rax
    imul %rcx, %rax
    lea (%rdx,%rax,8), %r9

    /* zero OUT row i */
    xor %eax, %eax              /* j = 0 */
.Lmm_z4\@:
    cmp -8(%rsp), %rax
    jae .Lmm_z1\@
    vmovupd %ymm0, (%r9,%rax,8)
    add $4, %rax
    jmp .Lmm_z4\@
.Lmm_z1\@:
    cmp \nreg, %rax
    jae .Lmm_zd\@
    vmovsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp .Lmm_z1\@
.Lmm_zd\@:

    mov %rsi, %r11              /* r11 = &Y[kk][0] */
    xor %r10d, %r10d            /* kk = 0 */
.Lmm_k\@:
    cmp \kreg, %r10
    jae .Lmm_kd\@
    vbroadcastsd (%r8), %ymm1   /* a = X[i][kk] in all 4 lanes */

    /* OUT[i][j] += a * Y[kk][j] for all j */
    xor %eax, %eax              /* j = 0 */
.Lmm_j4\@:
    cmp -8(%rsp), %rax
    jae .Lmm_j1\@
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd (%r9,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rax,8)
    add $4, %rax
    jmp .Lmm_j4\@
.Lmm_j1\@:
    cmp \nreg, %rax
    jae .Lmm_jd\@
    vmovsd (%r11,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r9,%rax,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r9,%rax,8)
    inc %rax
    jmp .Lmm_j1\@
.Lmm_jd\@:

    add $8, %r8                 /* next X column */
    lea (%r11,\nreg,8), %r11    /* next Y row */
    inc %r10
    jmp .Lmm_k\@
.Lmm_kd\@:

    inc %rcx
    cmp \mreg, %rcx
    jb .Lmm_i\@
.endm

mm3:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* After 6 pushes, stack args are at:
     *   A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
     *   C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)
     */
    mov %rdi, %rbx              /* rbx = ni */
    mov %rsi, %rbp              /* rbp = nj */
    mov %rdx, %r12              /* r12 = nk */
    mov %rcx, %r13              /* r13 = nl */
    mov %r8,  %r14              /* r14 = nm */
    mov %r9,  %r15              /* r15 = E  */

    /* E = A * B : (ni x nk) * (nk x nj)  -> m=ni, n=nj, k=nk */
    mov 56(%rsp), %rdi          /* X = A */
    mov 64(%rsp), %rsi          /* Y = B */
    mov %r15, %rdx              /* OUT = E */
    MM %rbx, %rbp, %r12

    /* F = C * D : (nj x nm) * (nm x nl)  -> m=nj, n=nl, k=nm */
    mov 80(%rsp), %rdi          /* X = C */
    mov 88(%rsp), %rsi          /* Y = D */
    mov 72(%rsp), %rdx          /* OUT = F */
    MM %rbp, %r13, %r14

    /* G = E * F : (ni x nj) * (nj x nl)  -> m=ni, n=nl, k=nj */
    mov %r15, %rdi              /* X = E */
    mov 72(%rsp), %rsi          /* Y = F */
    mov 96(%rsp), %rdx          /* OUT = G */
    MM %rbx, %r13, %rbp

    vzeroupper

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
