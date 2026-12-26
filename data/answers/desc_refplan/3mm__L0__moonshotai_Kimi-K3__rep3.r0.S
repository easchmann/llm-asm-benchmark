/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   A, B, F, C, D, G passed on the stack.
 * After pushing 6 callee-saved registers (48 bytes):
 *   A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
 *   C = 80(%rsp), D = 88(%rsp), G = 96(%rsp)
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * MATMUL:  X = Y * Z   (X is p x q, Y is p x r, Z is r x q, row-major)
 * Entry:   r13 = X, r14 = Y, r12 = Z
 *          \PREG = p, \RREG = r, \QREG = q   (preserved by the macro)
 * Uses:    rbx = i, rbp = k, rax = j, r10 = q & -4,
 *          r15 = current row of Z, ymm0..ymm2
 * X, E or F or G have undefined initial contents, so row i of X is
 * zeroed before accumulation.
 */
.macro MATMUL PREG, RREG, QREG
    mov     \QREG, %r10
    and     $-4, %r10               /* r10 = q & -4 */
    xor     %ebx, %ebx              /* i = 0 */
0:                                  /* --- row loop --- */
    cmp     \PREG, %rbx
    jge     9f
    /* zero X[i][0 .. q) */
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %eax, %eax
1:                                  /* zero, vector part */
    cmp     %r10, %rax
    jge     2f
    vmovupd %ymm1, (%r13,%rax,8)
    add     $4, %rax
    jmp     1b
2:                                  /* zero, scalar tail */
    cmp     \QREG, %rax
    jge     3f
    vmovsd  %xmm1, (%r13,%rax,8)
    add     $1, %rax
    jmp     2b
3:                                  /* --- k loop setup --- */
    xor     %ebp, %ebp              /* k = 0 */
    mov     %r12, %r15              /* r15 = &Z[0][0] */
4:                                  /* --- k loop --- */
    cmp     \RREG, %rbp
    jge     8f
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* ymm0 = Y[i][k] (x4) */
    xor     %eax, %eax              /* j = 0 */
5:                                  /* X[i][j] += Y[i][k] * Z[k][j], vectors */
    cmp     %r10, %rax
    jge     6f
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    jmp     5b
6:                                  /* scalar tail */
    cmp     \QREG, %rax
    jge     7f
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    add     $1, %rax
    jmp     6b
7:                                  /* next k */
    add     $1, %rbp
    lea     (%r15,\QREG,8), %r15    /* advance Z row by q elements */
    jmp     4b
8:                                  /* next row */
    add     $1, %rbx
    lea     (%r13,\QREG,8), %r13    /* X row += q */
    lea     (%r14,\RREG,8), %r14    /* Y row += r */
    jmp     0b
9:
.endm

mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* 1. E = A * B    (p = ni, r = nk, q = nj) */
    mov     56(%rsp), %r14          /* Y = A */
    mov     64(%rsp), %r12          /* Z = B */
    mov     %r9, %r13               /* X = E */
    MATMUL  %rdi, %rdx, %rsi

    /* 2. F = C * D    (p = nj, r = nm, q = nl) */
    mov     72(%rsp), %r13          /* X = F */
    mov     80(%rsp), %r14          /* Y = C */
    mov     88(%rsp), %r12          /* Z = D */
    MATMUL  %rsi, %r8, %rcx

    /* 3. G = E * F    (p = ni, r = nj, q = nl) */
    mov     96(%rsp), %r13          /* X = G */
    mov     %r9, %r14               /* Y = E */
    mov     72(%rsp), %r12          /* Z = F */
    MATMUL  %rdi, %rsi, %rcx

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
