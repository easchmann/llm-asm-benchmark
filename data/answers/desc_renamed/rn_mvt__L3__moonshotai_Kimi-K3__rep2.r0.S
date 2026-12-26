/* void cross_accumulate(const double *b, double *v, long n,
 *                       const double *K, double *u, const double *c)
 *
 *   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
 *
 * K is column-major: column j is the contiguous block K[j*n .. j*n+n-1].
 * For each column j:
 *     u[i] += b[j] * K[j*n+i]          (vector axpy)
 *     v[j] += sum_i K[j*n+i] * c[i]    (dot product of column j with c)
 * so each element of K is loaded only once per call.
 */
    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function
cross_accumulate:
    push    %rbx
    mov     %rdx, %rax
    and     $-4, %rax                       /* rax = n rounded down to a multiple of 4 */
    xor     %r10d, %r10d                    /* r10 = j */
    mov     %rcx, %r11                      /* r11 = &K[0][j], current column */

.Louter:
    cmp     %rdx, %r10
    jge     .Ldone

    vbroadcastsd (%rdi,%r10,8), %ymm5       /* ymm5 = b[j] in all 4 lanes */
    vxorpd  %ymm4, %ymm4, %ymm4             /* ymm4 = vector dot accumulator */
    vxorpd  %xmm6, %xmm6, %xmm6             /* xmm6 = scalar dot accumulator */
    xor     %ebx, %ebx                      /* rbx = i */

    /* ---- 4-wide body over i ---- */
.Lvec:
    cmp     %rax, %rbx
    jge     .Lrem
    vmovupd (%r11,%rbx,8), %ymm0            /* K(i..i+3, j) */
    vmovupd (%r8,%rbx,8), %ymm1             /* u[i..i+3] */
    vmulpd  %ymm0, %ymm5, %ymm3             /* b[j] * K */
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rbx,8)             /* u += b[j] * K(:,j) */
    vmovupd (%r9,%rbx,8), %ymm2             /* c[i..i+3] */
    vmulpd  %ymm2, %ymm0, %ymm3             /* K * c */
    vaddpd  %ymm3, %ymm4, %ymm4             /* dot accumulator */
    add     $4, %rbx
    jmp     .Lvec

    /* ---- scalar remainder over i ---- */
.Lrem:
    cmp     %rdx, %rbx
    jge     .Lhsum
    vmovsd  (%r11,%rbx,8), %xmm0            /* K(i,j) */
    vmovsd  (%r8,%rbx,8), %xmm1
    vmulsd  %xmm0, %xmm5, %xmm3             /* b[j] * K */
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rbx,8)
    vmovsd  (%r9,%rbx,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm3             /* K * c[i] */
    vaddsd  %xmm3, %xmm6, %xmm6
    inc     %rbx
    jmp     .Lrem

    /* ---- horizontal sum, accumulate into v[j] ---- */
.Lhsum:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4             /* lane0+lane2, lane1+lane3 */
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4             /* all four partials in low lane */
    vaddsd  %xmm6, %xmm4, %xmm4             /* plus scalar remainder */
    vmovsd  (%rsi,%r10,8), %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)            /* v[j] += dot(K(:,j), c) */

    lea     (%r11,%rdx,8), %r11             /* next column of K */
    inc     %r10
    jmp     .Louter

.Ldone:
    pop     %rbx
    vzeroupper
    ret
    .size   cross_accumulate, .-cross_accumulate

    .section .note.GNU-stack,"",@progbits
