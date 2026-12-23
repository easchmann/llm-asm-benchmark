/* x86-64 System V, AT&T syntax, GNU as
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv, returns info in rax
 *
 * Right-looking LU with partial pivoting, row-major.
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512) so that results are
 * bit-identical to the scalar reference (separate multiply and subtract).
 */

    .text
    .globl  lu
    .type   lu, @function
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    xor     %eax, %eax              /* info = 0                     */
    mov     %rdi, %r9
    shl     $3, %r9                 /* r9 = row stride in bytes     */
    xor     %r8d, %r8d              /* k = 0                        */

/* ======================= main k loop ======================= */
.Lk:
    cmp     %rdi, %r8
    jge     .Ldone

    /* rcx = &A[k][k] */
    mov     %r8, %rcx
    imul    %r9, %rcx
    add     %rsi, %rcx
    lea     (%rcx,%r8,8), %rcx

/* ---------------- pivot search ---------------- */
    vpcmpeqd %xmm7, %xmm7, %xmm7
    vpsrlq  $1, %xmm7, %xmm7        /* abs mask 0x7fff...ffff       */

    mov     %r8, %r10               /* p = k                        */
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0     /* best = |A[k][k]|             */
    mov     %r8, %r11               /* i = k                        */
    mov     %rcx, %r12              /* ptr = &A[i][k]               */
.Lps:
    inc     %r11
    cmp     %rdi, %r11
    jge     .Lpsd
    add     %r9, %r12
    vmovsd  (%r12), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1            /* |A[i][k]| ? best             */
    jbe     .Lps
    vmovapd %xmm1, %xmm0
    mov     %r11, %r10
    jmp     .Lps
.Lpsd:
    mov     %r10, (%rdx,%r8,8)      /* ipiv[k] = p                  */

/* ---------------- pivot test ---------------- */
    /* rbx = &A[p][k] */
    mov     %r10, %rbx
    imul    %r9, %rbx
    add     %rsi, %rbx
    lea     (%rbx,%r8,8), %rbx

    vxorpd  %xmm3, %xmm3, %xmm3
    vmovsd  (%rbx), %xmm2
    vucomisd %xmm3, %xmm2
    jp      .Lnz                    /* NaN  -> != 0                 */
    jne     .Lnz
    /* pivot is exactly zero */
    test    %rax, %rax
    jnz     .Lupd
    lea     1(%r8), %rax            /* info = k + 1                 */
    jmp     .Lupd

.Lnz:
    cmp     %r8, %r10
    je      .Lnoswap

/* ---------------- swap rows k and p ---------------- */
    mov     %r8, %r14
    shl     $3, %r14
    mov     %rcx, %r12
    sub     %r14, %r12              /* &A[k][0]                     */
    mov     %rbx, %r13
    sub     %r14, %r13              /* &A[p][0]                     */
    xor     %r14d, %r14d            /* j = 0                        */
.Lsw:
    vmovsd  (%r12,%r14,8), %xmm4
    vmovsd  (%r13,%r14,8), %xmm5
    vmovsd  %xmm5, (%r12,%r14,8)
    vmovsd  %xmm4, (%r13,%r14,8)
    inc     %r14
    cmp     %rdi, %r14
    jl      .Lsw

.Lnoswap:
/* ---------------- scale column k ---------------- */
    vmovsd  (%rcx), %xmm2           /* d = A[k][k] (after swap)     */
    mov     %r8, %r11               /* i = k                        */
    mov     %rcx, %r12
.Lsc:
    inc     %r11
    cmp     %rdi, %r11
    jge     .Lupd
    add     %r9, %r12
    vmovsd  (%r12), %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12)
    jmp     .Lsc

/* ---------------- trailing submatrix update ---------------- */
.Lupd:
    mov     %rdi, %r14
    sub     %r8, %r14
    dec     %r14                    /* m = n - k - 1                */
    jle     .Lknext

    mov     %r14, %r10              /* rows remaining               */
    lea     8(%rcx), %r13           /* &A[k][k+1]  (pivot row base) */
    lea     (%rcx,%r9), %r15        /* &A[k+1][k]                   */
    lea     (%r9,%r9,2), %rcx       /* rcx = 3 * stride             */

/* ---- four rows at a time ---- */
.Lrow4:
    cmp     $4, %r10
    jl      .Lrow1chk
    vbroadcastsd (%r15), %ymm12
    vbroadcastsd (%r15,%r9), %ymm13
    vbroadcastsd (%r15,%r9,2), %ymm14
    vbroadcastsd (%r15,%rcx), %ymm15
    mov     %r13, %rbp              /* pivot row ptr                */
    lea     8(%r15), %r11           /* &A[i][k+1]                   */
    mov     %r14, %rbx              /* j count                      */
.L4j4:
    cmp     $4, %rbx
    jl      .L4tail
    vmovupd (%rbp), %ymm0
    vmovupd (%r11), %ymm1
    vmovupd (%r11,%r9), %ymm2
    vmovupd (%r11,%r9,2), %ymm3
    vmovupd (%r11,%rcx), %ymm4
    vmulpd  %ymm12, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm1, (%r11)
    vmovupd %ymm2, (%r11,%r9)
    vmovupd %ymm3, (%r11,%r9,2)
    vmovupd %ymm4, (%r11,%rcx)
    add     $32, %rbp
    add     $32, %r11
    sub     $4, %rbx
    jmp     .L4j4
.L4tail:
    test    %rbx, %rbx
    jz      .L4done
.L4t1:
    vmovsd  (%rbp), %xmm0
    vmovsd  (%r11), %xmm1
    vmovsd  (%r11,%r9), %xmm2
    vmovsd  (%r11,%r9,2), %xmm3
    vmovsd  (%r11,%rcx), %xmm4
    vmulsd  %xmm12, %xmm0, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm0, %xmm5
    vsubsd  %xmm5, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm0, %xmm5
    vsubsd  %xmm5, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm0, %xmm5
    vsubsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm1, (%r11)
    vmovsd  %xmm2, (%r11,%r9)
    vmovsd  %xmm3, (%r11,%r9,2)
    vmovsd  %xmm4, (%r11,%rcx)
    add     $8, %rbp
    add     $8, %r11
    dec     %rbx
    jnz     .L4t1
.L4done:
    lea     (%r15,%rcx), %r15
    add     %r9, %r15               /* advance 4 rows               */
    sub     $4, %r10
    jmp     .Lrow4

/* ---- remaining rows, one at a time ---- */
.Lrow1chk:
    test    %r10, %r10
    jz      .Lknext
.Lrow1:
    vbroadcastsd (%r15), %ymm12
    mov     %r13, %rbp
    lea     8(%r15), %r11
    mov     %r14, %rbx
.L1j4:
    cmp     $4, %rbx
    jl      .L1tail
    vmovupd (%rbp), %ymm0
    vmovupd (%r11), %ymm1
    vmulpd  %ymm12, %ymm0, %ymm5
    vsubpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    add     $32, %rbp
    add     $32, %r11
    sub     $4, %rbx
    jmp     .L1j4
.L1tail:
    test    %rbx, %rbx
    jz      .L1done
.L1t1:
    vmovsd  (%rbp), %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm12, %xmm0, %xmm5
    vsubsd  %xmm5, %xmm1, %xmm1
    vmovsd  %xmm1, (%r11)
    add     $8, %rbp
    add     $8, %r11
    dec     %rbx
    jnz     .L1t1
.L1done:
    add     %r9, %r15
    dec     %r10
    jnz     .Lrow1

.Lknext:
    inc     %r8
    jmp     .Lk

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
