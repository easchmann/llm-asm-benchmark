/* gemm.S - AVX implementation of C = alpha*A*B + beta*C */
#include <sys/asm.h>

.globl gemm
.type gemm, @function
gemm:
    /* Prologue: save callee-saved rbx */
    pushq   %rbx

    /* rbx = nj & -4 (end of vector part over columns) */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* Broadcast beta to ymm5 (four lanes) */
    vbroadcastsd %xmm1, %ymm5

    /* rdi = ni (row counter), rsi = nj, rdx = nk
       rcx = C (current row), r8 = A (current row), r9 = B (base)
       r10 will point to current row of B, r11 = k, rax = j */

    /* Outer loop over rows of C */
    testq   %rdi, %rdi
    jz      .Lend_rows

.Lrow_loop:
    /* ---- Scale current row of C by beta ---- */
    xorl    %eax, %eax                /* j = 0 */
    cmpq    $0, %rbx
    je      .Lscale_scalar

.Lscale_vector:
    vmovupd (%rcx,%rax,8), %ymm3      /* load C[i][j..j+3] */
    vmulpd  %ymm5, %ymm3, %ymm3       /* multiply by beta */
    vmovupd %ymm3, (%rcx,%rax,8)      /* store back */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lscale_vector

.Lscale_scalar:
    cmpq    %rsi, %rax
    jge     .Lafter_scale
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lscale_scalar

.Lafter_scale:
    /* ---- Loop over k (0 .. nk-1) ---- */
    xorq    %r11, %r11                /* k = 0 */
    movq    %r9, %r10                 /* r10 = B (row 0) */

.Lk_loop:
    cmpq    %rdx, %r11
    jge     .Lend_k_loop

    /* s = alpha * A[i][k] */
    movsd   (%r8,%r11,8), %xmm2
    mulsd   %xmm0, %xmm2              /* xmm2 = s (alpha * A[i][k]) */
    vbroadcastsd %xmm2, %ymm2         /* ymm2 = [s, s, s, s] */

    /* Vector part over columns */
    xorl    %eax, %eax                /* j = 0 */
    cmpq    $0, %rbx
    je      .Lk_scalar

.Lk_vector:
    vmovupd (%rcx,%rax,8), %ymm3      /* C[i][j..j+3] */
    vmovupd (%r10,%rax,8), %ymm4      /* B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4       /* s * B[k][j..j+3] */
    vaddpd  %ymm4, %ymm3, %ymm3       /* C += s*B */
    vmovupd %ymm3, (%rcx,%rax,8)      /* store */
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .Lk_vector

.Lk_scalar:
    cmpq    %rsi, %rax
    jge     .Lafter_k_inner
    movsd   (%rcx,%rax,8), %xmm3      /* C[i][j] */
    movsd   (%r10,%rax,8), %xmm4      /* B[k][j] */
    mulsd   %xmm2, %xmm4              /* s * B[k][j] */
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lk_scalar

.Lafter_k_inner:
    /* Advance to next row of B: r10 += 8*nj */
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jl      .Lk_loop

.Lend_k_loop:
    /* Advance C row pointer: rcx += 8*nj */
    leaq    (%rcx,%rsi,8), %rcx
    /* Advance A row pointer: r8 += 8*nk */
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Lrow_loop

.Lend_rows:
    /* Epilogue */
    popq    %rbx
    vzeroupper
    ret

.size gemm, .-gemm
