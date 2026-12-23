    .text
    .globl  lu
    .type   lu, @function

/* long lu(long n, double *A, long *ipiv)
 *   rdi = n
 *   rsi = A
 *   rdx = ipiv
 */
lu:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8          /* r8  = n */
    mov     %rsi, %r9          /* r9  = A base */
    mov     %rdx, %r10         /* r10 = ipiv */

    xor     %eax, %eax         /* return value = 0 (no singular column yet) */

    test    %r8, %r8
    jle     .Ldone

    lea     0(,%r8,8), %r11    /* r11 = n*8 = row stride in bytes */

    xor     %rbx, %rbx         /* rbx = k */

.Lkloop:
    cmp     %r8, %rbx
    jge     .Ldone

    /* ---- find pivot: max |A[i*n+k]| for i = k .. n-1 ---- */
    /* address of A[k*n+k] */
    mov     %rbx, %r12
    imul    %r11, %r12         /* r12 = k*n*8 */
    lea     (%r9,%r12), %r13   /* r13 = &A[k*n] */
    lea     (%r13,%rbx,8), %r14 /* r14 = &A[k*n+k] */

    mov     %rbx, %r15         /* r15 = best index p = k */
    movsd   (%r14), %xmm0
    andpd   .Labsmask(%rip), %xmm0   /* xmm0 = best = |A[k][k]| */

    mov     %rbx, %rcx         /* rcx = i */
    mov     %r14, %rsi         /* rsi = &A[i*n+k] */

.Lpivloop:
    inc     %rcx
    cmp     %r8, %rcx
    jge     .Lpivdone
    add     %r11, %rsi
    movsd   (%rsi), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    comisd  %xmm0, %xmm1       /* if |a| > best */
    jbe     .Lpivloop
    movapd  %xmm1, %xmm0
    mov     %rcx, %r15
    jmp     .Lpivloop

.Lpivdone:
    mov     %r15, (%r10,%rbx,8)   /* ipiv[k] = p */

    /* if best == 0 -> singular column */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .Lsingular            /* best <= 0 means best == 0 (abs) */

    /* ---- swap rows k and p (full length n) if p != k ---- */
    cmp     %rbx, %r15
    je      .Lnoswap

    mov     %r15, %rcx
    imul    %r11, %rcx
    lea     (%r9,%rcx), %rdi      /* rdi = &A[p*n] */
    mov     %r13, %rsi            /* rsi = &A[k*n] */
    xor     %rcx, %rcx            /* j = 0 */

    mov     %r8, %r12
    and     $-4, %r12             /* n rounded down to multiple of 4 */
    jmp     .Lswaptest4
.Lswap4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    vmovupd %ymm0, (%rdi,%rcx,8)
    add     $4, %rcx
.Lswaptest4:
    cmp     %r12, %rcx
    jl      .Lswap4

    jmp     .Lswaptest1
.Lswap1:
    movsd   (%rsi,%rcx,8), %xmm0
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   %xmm1, (%rsi,%rcx,8)
    movsd   %xmm0, (%rdi,%rcx,8)
    inc     %rcx
.Lswaptest1:
    cmp     %r8, %rcx
    jl      .Lswap1

.Lnoswap:
    /* ---- scale column k below diagonal ---- */
    /* r13 = &A[k*n], r14 = &A[k*n+k] */
    vbroadcastsd (%r14), %ymm7     /* pivot value */
    movsd   (%r14), %xmm6
    /* reciprocal-free: use division per element for accuracy */

    lea     1(%rbx), %rcx          /* i = k+1 */
    cmp     %r8, %rcx
    jge     .Lnextk

    mov     %r14, %rsi             /* &A[i*n+k], will advance */

.Lscaleloop:
    add     %r11, %rsi
    movsd   (%rsi), %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, (%rsi)
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lscaleloop

    /* ---- rank-1 update: A[i][j] -= A[i][k]*A[k][j], i>k, j>k ---- */
    mov     %r8, %r12
    sub     %rbx, %r12
    dec     %r12                   /* r12 = number of columns to the right = n-1-k */
    test    %r12, %r12
    jle     .Lnextk

    /* r13 = &A[k*n]; pivot row segment starts at &A[k*n + k+1] */
    lea     8(%r14), %r15          /* r15 = &A[k*n+k+1] (pivot row seg) */

    /* vector tail bounds relative to segment */
    mov     %r12, %rdi
    and     $-4, %rdi              /* rdi = m4 = (n-1-k) & ~3 */

    lea     1(%rbx), %rcx          /* i = k+1 */
    lea     (%r14,%r11), %rsi      /* rsi = &A[i*n+k] for i=k+1 */

.Lupdrow:
    vbroadcastsd (%rsi), %ymm0     /* l = A[i][k] */
    lea     8(%rsi), %r14          /* target row segment &A[i*n+k+1] */

    xor     %rdx, %rdx             /* jj = 0 */
    test    %rdi, %rdi
    jle     .Lupdtail

.Lupd4:
    vmovupd (%r15,%rdx,8), %ymm1
    vmovupd (%r14,%rdx,8), %ymm2
    vfnmadd231pd %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%r14,%rdx,8)
    add     $4, %rdx
    cmp     %rdi, %rdx
    jl      .Lupd4

.Lupdtail:
    cmp     %r12, %rdx
    jge     .Lupdnext
.Lupd1:
    vmovsd  (%r15,%rdx,8), %xmm1
    vmovsd  (%r14,%rdx,8), %xmm2
    vfnmadd231sd %xmm0, %xmm1, %xmm2
    vmovsd  %xmm2, (%r14,%rdx,8)
    inc     %rdx
    cmp     %r12, %rdx
    jl      .Lupd1

.Lupdnext:
    add     %r11, %rsi
    inc     %rcx
    cmp     %r8, %rcx
    jl      .Lupdrow

.Lnextk:
    inc     %rbx
    jmp     .Lkloop

.Lsingular:
    /* record first failing column (k+1) if not already recorded */
    test    %rax, %rax
    jnz     .Lnextk
    lea     1(%rbx), %rax
    jmp     .Lnextk

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   lu, .-lu

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
