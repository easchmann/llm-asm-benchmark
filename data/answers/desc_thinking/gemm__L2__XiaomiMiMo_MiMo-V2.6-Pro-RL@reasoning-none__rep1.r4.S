/* gemm: C = alpha * A * B + beta * C */
/* A: ni x nk row-major, B: nk x nj row-major, C: ni x nj row-major */
/* System V ABI:
     rdi = ni, rsi = nj, rdx = nk,
     xmm0 = alpha, xmm1 = beta,
     rcx = C, r8 = A, r9 = B
*/

.globl gemm
.type gemm, @function

gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx        /* rbx = ni */
    mov %rsi, %r12        /* r12 = nj */
    mov %rdx, %r13        /* r13 = nk */
    mov %rcx, %r14        /* r14 = C */
    mov %r8,  %r15        /* r15 = A */

    sub $0x40, %rsp
    mov %r9,  0x00(%rsp)  /* [rsp+0x00] = B */

    /* stride_A = nk*8 = offset A[i,k] -> A[i,k+1]  ... row stride for A rows */
    /* For A row-major ni x nk: A[i,k] = A + i*(nk*8) + k*8 */
    mov %r13, %rax
    shl $3, %rax
    mov %rax, 0x10(%rsp)  /* [rsp+0x10] = nk*8  (A row stride) */

    /* stride_B = nj*8 = row stride for B, AND col stride for C's columns */
    /* For B row-major nk x nj: B[k,j] = B + k*(nj*8) + j*8 */
    /* For C row-major ni x nj: C[i,j] = C + i*(nj*8) + j*8 */
    mov %r12, %rax
    shl $3, %rax
    mov %rax, 0x18(%rsp)  /* [rsp+0x18] = nj*8  (B row stride / C row stride) */

    /* Broadcast alpha, beta */
    vbroadcastsd %xmm0, %ymm14   /* ymm14 = alpha (only scalar lane used) */
    vbroadcastsd %xmm1, %ymm15   /* ymm15 = beta  (only scalar lane used) */

    /* Pointers for row i loop */
    mov %r15, %r8         /* r8 = A row pointer (A + i*nk*8) */
    mov %r14, %r11        /* r11 = C row pointer (C + i*nj*8) */
    mov %rbx, %rbp        /* rbp = i counter */

.Lrow_i:
    /* For each j in [0, nj): */
    mov 0x00(%rsp), %r10  /* r10 = B[0, j] column ptr, starts at B[0,0] */
    mov %r11, %r9         /* r9  = C[i, 0] row ptr */
    mov %r12, %rsi        /* rsi = j counter */

.Lcol_j:
    /* acc = sum_k A[i,k] * B[k,j] */
    xorpd %xmm0, %xmm0

    /* rdx = pointer into A row i, walking over k */
    mov %r8, %rdx         /* rdx = A[i, 0] */

    /* rdi = pointer into B column j, walking over k */
    mov %r10, %rdi        /* rdi = B[0, j] */

    mov %r13, %rax        /* rax = k counter */
.Lk_loop:
    vmovsd   (%rdx), %xmm1
    vmovsd   (%rdi), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm3
    vaddsd   %xmm3, %xmm0, %xmm0

    add $8, %rdx                    /* A[i, k+1] */
    add 0x18(%rsp), %rdi            /* B[k+1, j] : += nj*8 */

    dec %rax
    jg .Lk_loop

    /* C[i,j] = alpha * acc + beta * C[i,j] */
    vmovsd   (%r9), %xmm4
    vmulsd   %xmm14, %xmm0, %xmm0
    vfmadd231sd %xmm15, %xmm4, %xmm0
    vmovsd   %xmm0, (%r9)

    /* Advance j */
    add $8, %r10                  /* B[0, j+1] */
    add $8, %r9                   /* C[i, j+1] */
    dec %rsi
    jg .Lcol_j

    /* Advance i */
    add 0x10(%rsp), %r8           /* A[i+1, 0] : += nk*8 */
    add 0x18(%rsp), %r11          /* C[i+1, 0] : += nj*8 */
    dec %rbp
    jg .Lrow_i

    vzeroupper
    add $0x40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
