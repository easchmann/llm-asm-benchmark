    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    /* rdi = n, rsi = A */
    mov     %rdi, %r8        /* r8 = n */
    mov     %rsi, %r9        /* r9 = rowJ pointer, starts at A (row 0) */
    mov     %r8, %r11
    shl     $3, %r11         /* r11 = n * 8  (row stride in bytes) */

    xor     %rcx, %rcx       /* rcx = j = 0 */

.Louter:
    cmp     %r8, %rcx
    jge     .Ldone           /* if j >= n, finished successfully */

    /* d = A[j][j] */
    lea     (%r9,%rcx,8), %rdx   /* rdx = &A[j][j] */
    movsd   (%rdx), %xmm0        /* xmm0 = d */

    /* d -= sum_{k=0}^{j-1} A[j][k]^2 */
    xor     %rax, %rax           /* k = 0 */
.Lksum:
    cmp     %rcx, %rax
    jge     .Lksum_done
    movsd   (%r9,%rax,8), %xmm1  /* A[j][k] */
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    inc     %rax
    jmp     .Lksum
.Lksum_done:

    /* if not (d > 0) return j+1 */
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0      /* compares xmm0 (d) with xmm1 (0.0) */
    jbe     .Lfail            /* CF=1 or ZF=1 -> d<=0 or unordered (NaN) */

    sqrtsd  %xmm0, %xmm0      /* xmm0 = sqrt(d) = A[j][j] */
    movsd   %xmm0, (%rdx)     /* store A[j][j] */

    /* inner loop over rows i = j+1 .. n-1 */
    lea     (%r9,%r11), %r10  /* r10 = rowI pointer, starts at row j+1 */
    lea     1(%rcx), %rdi     /* rdi = i = j+1 */

.Linner:
    cmp     %r8, %rdi
    jge     .Linner_done

    xorpd   %xmm2, %xmm2      /* sum = 0 */
    xor     %rax, %rax        /* k = 0 */
.Lk2:
    cmp     %rcx, %rax
    jge     .Lk2_done
    movsd   (%r10,%rax,8), %xmm3  /* A[i][k] */
    movsd   (%r9,%rax,8), %xmm4   /* A[j][k] */
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    inc     %rax
    jmp     .Lk2
.Lk2_done:

    lea     (%r10,%rcx,8), %rdx   /* &A[i][j] */
    movsd   (%rdx), %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    movsd   %xmm3, (%rdx)

    add     %r11, %r10        /* next row i */
    inc     %rdi
    jmp     .Linner
.Linner_done:

    inc     %rcx
    add     %r11, %r9         /* next row j */
    jmp     .Louter

.Lfail:
    lea     1(%rcx), %rax
    ret

.Ldone:
    xor     %rax, %rax
    ret

    .size cholesky, .-cholesky
