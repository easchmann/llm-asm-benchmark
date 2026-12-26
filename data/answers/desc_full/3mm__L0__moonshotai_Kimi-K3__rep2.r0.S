/* mm3.S — triple matrix multiply:
 *   E = A*B (ni x nk * nk x nj)
 *   F = C*D (nj x nm * nm x nl)
 *   G = E*F (ni x nj * nj x nl)
 * Row-major, double precision.  AVX 4-wide over columns; each output
 * element accumulates its products in ascending k order, matching the
 * reference scalar loop bit-for-bit (no FMA used).
 *
 * System V AMD64 args:
 *   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *   stack: A, B, F, C, D, G
 */

    .text

/* GEMM kernel inline macro.
 *   r10 = m (rows of A/C), r11 = k (cols of A = rows of B),
 *   r12 = n (cols of B/C), r13 = C, r14 = A, r15 = B
 * scratch: rax, rcx, rdx, rsi, rdi, r8, r9, ymm0-ymm3
 * preserves rbx, rbp
 */
.macro GEMM
    mov     %r12, %r9
    andq    $-4, %r9                /* r9 = vector column count (n & ~3) */
    xor     %eax, %eax              /* i = 0 */
.Lm3_i\@:
    cmp     %r10, %rax
    jge     .Lm3_idone\@
    mov     %rax, %rsi              /* rsi = A + i*k*8 (A row) */
    imul    %r11, %rsi
    lea     (%r14,%rsi,8), %rsi
    mov     %rax, %rdi              /* rdi = C + i*n*8 (C row) */
    imul    %r12, %rdi
    lea     (%r13,%rdi,8), %rdi
    /* zero C row */
    vxorpd  %ymm3, %ymm3, %ymm3
    xor     %edx, %edx              /* j = 0 */
.Lm3_z4\@:
    cmp     %r9, %rdx
    jge     .Lm3_zr\@
    vmovupd %ymm3, (%rdi,%rdx,8)
    add     $4, %rdx
    jmp     .Lm3_z4\@
.Lm3_zr\@:
    cmp     %r12, %rdx
    jge     .Lm3_zdone\@
    vmovsd  %xmm3, (%rdi,%rdx,8)
    inc     %rdx
    jmp     .Lm3_zr\@
.Lm3_zdone\@:
    /* k loop */
    xor     %ecx, %ecx              /* k = 0 */
.Lm3_k\@:
    cmp     %r11, %rcx
    jge     .Lm3_kdone\@
    mov     %rcx, %r8               /* r8 = B + k*n*8 (B row) */
    imul    %r12, %r8
    lea     (%r15,%r8,8), %r8
    vbroadcastsd (%rsi,%rcx,8), %ymm0   /* ymm0 = A[i][k] x4 */
    xor     %edx, %edx              /* j = 0 */
.Lm3_j\@:
    cmp     %r9, %rdx
    jge     .Lm3_jr\@
    vmovupd (%r8,%rdx,8), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  (%rdi,%rdx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rdx,8)
    add     $4, %rdx
    jmp     .Lm3_j\@
.Lm3_jr\@:
    cmp     %r12, %rdx
    jge     .Lm3_jdone\@
    vmovsd  (%rsi,%rcx,8), %xmm0
    vmulsd  (%r8,%rdx,8), %xmm0, %xmm0
    vaddsd  (%rdi,%rdx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)
    inc     %rdx
    jmp     .Lm3_jr\@
.Lm3_jdone\@:
    inc     %rcx
    jmp     .Lm3_k\@
.Lm3_kdone\@:
    inc     %rax
    jmp     .Lm3_i\@
.Lm3_idone\@:
.endm

    .globl  mm3
    .type   mm3, @function
mm3:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $24, %rsp
    /* stack args now at: A=80(%rsp) B=88 F=96 C=104 D=112 G=120 */

    mov     %rdi, %rbx              /* rbx = ni (persists) */
    mov     %rsi, %rbp              /* rbp = nj (persists) */
    mov     %rcx, 0(%rsp)           /* save nl */
    mov     %r8,  8(%rsp)           /* save nm */
    mov     %r9, 16(%rsp)           /* save E */

    /* E = A * B : m=ni, k=nk, n=nj */
    mov     %rbx, %r10
    mov     %rdx, %r11              /* nk */
    mov     %rbp, %r12              /* nj */
    mov     %r9,  %r13              /* E */
    mov     80(%rsp), %r14          /* A */
    mov     88(%rsp), %r15          /* B */
    GEMM

    /* F = C * D : m=nj, k=nm, n=nl */
    mov     %rbp, %r10
    mov     8(%rsp), %r11           /* nm */
    mov     0(%rsp), %r12           /* nl */
    mov     96(%rsp), %r13          /* F */
    mov     104(%rsp), %r14         /* C */
    mov     112(%rsp), %r15         /* D */
    GEMM

    /* G = E * F : m=ni, k=nj, n=nl */
    mov     %rbx, %r10
    mov     %rbp, %r11              /* nj */
    mov     0(%rsp), %r12           /* nl */
    mov     120(%rsp), %r13         /* G */
    mov     16(%rsp), %r14          /* E */
    mov     96(%rsp), %r15          /* F */
    GEMM

    vzeroupper
    add     $24, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
