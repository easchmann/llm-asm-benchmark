/*
 * GEMM: C = alpha * A * B + beta * C
 * A: ni x nk, B: nk x nj, C: ni x nj (row-major)
 * x86-64 AVX2 implementation
 */
#include <sys/asm.h>

.text
.align 16
.globl gemm
.type gemm, @function

gemm:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Move arguments to callee-saved registers ---------- */
    /* RDI=ni, RSI=nj, RDX=nk, XMM0=alpha, XMM1=beta, RCX=C, R8=A, R9=B */
    movq    %rdi, %rbx        /* RBX = ni */
    movq    %rsi, %r12        /* R12 = nj */
    movq    %rdx, %r13        /* R13 = nk */
    movq    %rcx, %r14        /* R14 = C (current row pointer) */
    movq    %r8,  %r15        /* R15 = A (current row pointer) */
    movq    %r9,  %rbp        /* RBP = B (base pointer) */

    /* ---------- Compute strides ---------- */
    /* row_stride = nj * 8 bytes */
    leaq    (%r12,%r12,3), %r10   /* R10 = nj * 4 */
    shlq    $1, %r10              /* R10 = nj * 8 (row_stride) */

    /* A_row_stride = nk * 8 bytes */
    leaq    (%r13,%r13,3), %r11   /* R11 = nk * 4 */
    shlq    $1, %r11              /* R11 = nk * 8 */

    /* vector_limit = largest multiple of 4 <= nj */
    movq    %r12, %r9
    andq    $-4, %r9              /* R9 = nj & ~3 */

    /* Broadcast beta to YMM1 */
    vbroadcastsd    %xmm1, %ymm1  /* YMM1 = [beta, beta, beta, beta] */

    /* Alpha stays in XMM0 */

    /* ---------- Outer loop over i (rows of A and C) ---------- */
    xorq    %rcx, %rcx            /* RCX = i = 0 */
.Louter_loop:
    cmpq    %rbx, %rcx
    jge     .Louter_done

    /* ---- Scale current row of C by beta ---- */
    /* Vector part: j = 0 .. vector_limit-1 step 4 */
    xorq    %rdi, %rdi            /* RDI = j = 0 */
    testq   %r9, %r9
    jz      .Lscale_scalar_start
.Lscale_vector:
    vmovupd (%r14,%rdi,8), %ymm3  /* Load 4 doubles from C row */
    vmulpd  %ymm1, %ymm3, %ymm3   /* Multiply by beta */
    vmovupd %ymm3, (%r14,%rdi,8)  /* Store back */
    addq    $4, %rdi
    cmpq    %r9, %rdi
    jl      .Lscale_vector

    /* Scalar remainder: j = vector_limit .. nj-1 */
.Lscale_scalar_start:
    cmpq    %r12, %rdi
    jge     .Lscale_done
.Lscale_scalar:
    movsd   (%r14,%rdi,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%rdi,8)
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Lscale_scalar
.Lscale_done:

    /* ---- Middle loop over k (columns of A / rows of B) ---- */
    movq    %rbp, %rax            /* RAX = current B row pointer (starts at B base) */
    xorq    %rsi, %rsi            /* RSI = k = 0 */
.Lmiddle_loop:
    cmpq    %r13, %rsi
    jge     .Lmiddle_done

    /* Load A[i][k], multiply by alpha, broadcast to YMM2 */
    movsd   (%r15,%rsi,8), %xmm6      /* XMM6 = A[i][k] */
    mulsd   %xmm0, %xmm6              /* XMM6 = alpha * A[i][k] */
    vbroadcastsd %xmm6, %ymm2         /* YMM2 = [alpha*A[i][k]] x 4 */

    /* ---- Inner loop over j (columns of B and C) ---- */
    /* Vector part: j = 0 .. vector_limit-1 step 4 */
    xorq    %rdi, %rdi            /* RDI = j = 0 */
    testq   %r9, %r9
    jz      .Linner_scalar_start
.Linner_vector:
    vmovupd (%rax,%rdi,8), %ymm3      /* Load B[k][j:j+4] */
    vmulpd  %ymm2, %ymm3, %ymm3       /* Multiply by alpha*A[i][k] */
    vmovupd (%r14,%rdi,8), %ymm4      /* Load C[i][j:j+4] */
    vaddpd  %ymm3, %ymm4, %ymm4       /* Accumulate */
    vmovupd %ymm4, (%r14,%rdi,8)      /* Store back to C */
    addq    $4, %rdi
    cmpq    %r9, %rdi
    jl      .Linner_vector

    /* Scalar remainder: j = vector_limit .. nj-1 */
.Linner_scalar_start:
    cmpq    %r12, %rdi
    jge     .Linner_done
.Linner_scalar:
    movsd   (%rax,%rdi,8), %xmm3      /* Load B[k][j] */
    mulsd   %xmm6, %xmm3              /* Multiply by alpha*A[i][k] */
    movsd   (%r14,%rdi,8), %xmm4      /* Load C[i][j] */
    addsd   %xmm3, %xmm4              /* Accumulate */
    movsd   %xmm4, (%r14,%rdi,8)      /* Store back */
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Linner_scalar
.Linner_done:

    /* Advance B row pointer by row_stride */
    addq    %r10, %rax
    incq    %rsi
    jmp     .Lmiddle_loop
.Lmiddle_done:

    /* Advance C row pointer and A row pointer */
    addq    %r10, %r14            /* C_row += row_stride */
    addq    %r11, %r15            /* A_row += A_row_stride */
    incq    %rcx
    jmp     .Louter_loop
.Louter_done:

    /* ---------- Epilogue ---------- */
    vzeroupper                    /* Clean upper YMM state */

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
