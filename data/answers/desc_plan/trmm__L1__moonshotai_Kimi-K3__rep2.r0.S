/* trmm.S
 *
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * A is m x m unit lower triangular (only A[k][i], k > i, is read),
 * B is m x n, both row-major, B updated in place:
 *   B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 * rows processed in increasing i so all B rows read are still original.
 *
 * ISA: AVX (256-bit main path, 128-bit and scalar tails; register-form
 * vbroadcastsd is the only AVX2-encoding used, which is permitted).
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              /* r12 = m                     */
    mov     %rsi, %r13              /* r13 = n                     */
    mov     %rdx, %r14              /* r14 = A base                */
    mov     %rcx, %r15              /* r15 = B base                */

    vbroadcastsd %xmm0, %ymm13      /* ymm13 = alpha x4; xmm13 = alpha */

    lea     0(,%r12,8), %rbp        /* rbp = m*8  (A row stride)   */
    lea     0(,%r13,8), %rdx        /* rdx = n*8  (B row stride)   */

    mov     %r13, %rsi
    and     $-4, %rsi
    lea     0(,%rsi,8), %rsi        /* rsi = (n & -4)*8 byte limit */
    mov     %r13, %rcx
    and     $3, %rcx                /* rcx = n & 3 (tail bits)     */

    xor     %ebx, %ebx              /* rbx = i = 0                 */
    mov     %r15, %r10              /* r10 = &B[0][0]              */

.Lrow:
    xor     %edi, %edi              /* rdi = column byte offset    */

/* -------- 4 columns per iteration (ymm) -------- */
.Lcol4:
    cmp     %rsi, %rdi
    jge     .Lcol4_done
    vmovupd (%r10,%rdi), %ymm0      /* acc = B[i][j..j+3]          */

    lea     1(%rbx), %r8            /* k = i+1                     */
    mov     %r8, %rax
    imul    %rbp, %rax              /* (i+1)*m*8                   */
    lea     (%r14,%rbx,8), %r9
    add     %rax, %r9               /* r9  = &A[i+1][i]            */
    lea     (%r10,%rdx), %r11       /* r11 = &B[i+1][0]            */

.Lk4:
    cmp     %r12, %r8               /* while (k < m)               */
    jge     .Lk4_done
    vbroadcastsd (%r9), %ymm1       /* A[k][i] in all lanes        */
    vmovupd (%r11,%rdi), %ymm2      /* B[k][j..j+3]                */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    inc     %r8
    add     %rbp, %r9               /* next A row, same column     */
    add     %rdx, %r11              /* next B row                  */
    jmp     .Lk4
.Lk4_done:
    vmulpd  %ymm13, %ymm0, %ymm0    /* alpha * (B + sum)           */
    vmovupd %ymm0, (%r10,%rdi)
    add     $32, %rdi
    jmp     .Lcol4
.Lcol4_done:

/* -------- 2-column tail if bit 1 of (n&3) set -------- */
    test    $2, %cl
    je      .Lcol2_done
    vmovupd (%r10,%rdi), %xmm0
    lea     1(%rbx), %r8
    mov     %r8, %rax
    imul    %rbp, %rax
    lea     (%r14,%rbx,8), %r9
    add     %rax, %r9
    lea     (%r10,%rdx), %r11
.Lk2:
    cmp     %r12, %r8
    jge     .Lk2_done
    vmovddup (%r9), %xmm1           /* A[k][i] in both lanes       */
    vmovupd (%r11,%rdi), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    inc     %r8
    add     %rbp, %r9
    add     %rdx, %r11
    jmp     .Lk2
.Lk2_done:
    vmulpd  %xmm13, %xmm0, %xmm0
    vmovupd %xmm0, (%r10,%rdi)
    add     $16, %rdi
.Lcol2_done:

/* -------- scalar tail if bit 0 of (n&3) set -------- */
    test    $1, %cl
    je      .Lcol1_done
    vmovsd  (%r10,%rdi), %xmm0
    lea     1(%rbx), %r8
    mov     %r8, %rax
    imul    %rbp, %rax
    lea     (%r14,%rbx,8), %r9
    add     %rax, %r9
    lea     (%r10,%rdx), %r11
.Lk1:
    cmp     %r12, %r8
    jge     .Lk1_done
    vmovsd  (%r9), %xmm1            /* A[k][i]                     */
    vmovsd  (%r11,%rdi), %xmm2      /* B[k][j]                     */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %r8
    add     %rbp, %r9
    add     %rdx, %r11
    jmp     .Lk1
.Lk1_done:
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rdi)
.Lcol1_done:

    add     %rdx, %r10              /* advance to next row of B    */
    inc     %rbx
    cmp     %r12, %rbx              /* while (i < m)               */
    jl      .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
