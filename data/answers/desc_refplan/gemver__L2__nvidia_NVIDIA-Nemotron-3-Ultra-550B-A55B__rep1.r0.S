/* gemver.S - x86-64 AVX2 implementation */
#include <asm/asm.h>

.section .text
.align 16
.global gemver
.type gemver, @function

gemver:
    /* ---------- prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- load stack arguments (after 5 pushes, rsp+40) ---------- */
    movq    48(%rsp), %r10      /* w */
    movq    56(%rsp), %r11      /* x */
    movq    64(%rsp), %rbx      /* y */
    movq    72(%rsp), %r12      /* z */

    /* ---------- constants ---------- */
    movq    %rdi, %rax
    andq    $-4, %rax           /* rax = n & -4 */
    movq    %rax, %r15          /* r15 = vector loop bound */

    /* xmm0 = alpha, xmm1 = beta (keep them) */

    /* ============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T
     * ============================================================ */
    movq    %rsi, %r13          /* r13 = current row of A */
    xorl    %r14d, %r14d        /* r14 = row index i */

.Lrow_A:
    /* broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   /* ymm2 = u1[i] */
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm3, %ymm3   /* ymm3 = u2[i] */

    /* vector loop over columns */
    xorq    %rax, %rax
    testq   %r15, %r15
    je      .Lscalar_tail_A

.Lvec_A:
    vmovupd (%rcx,%rax,8), %ymm4        /* v1[j:j+3] */
    vmovupd (%r9,%rax,8), %ymm5         /* v2[j:j+3] */
    vmovupd (%r13,%rax,8), %ymm6        /* A[i][j:j+3] */

    vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1 */
    vmulpd  %ymm3, %ymm5, %ymm5         /* u2[i]*v2 */
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jne     .Lvec_A

.Lscalar_tail_A:
    cmpq    %rdi, %rax
    jge     .Lrow_done_A

.Lscalar_A:
    movsd   (%rcx,%rax,8), %xmm4        /* v1[j] */
    mulsd   %xmm2, %xmm4                /* u1[i]*v1[j] */
    movsd   (%r9,%rax,8), %xmm5         /* v2[j] */
    mulsd   %xmm3, %xmm5                /* u2[i]*v2[j] */
    movsd   (%r13,%rax,8), %xmm6        /* A[i][j] */
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r13,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lscalar_A

.Lrow_done_A:
    addq    %rdi, %r13
    leaq    (%r13,%rdi,8), %r13         /* r13 += n*8 (next row) */
    incq    %r14
    cmpq    %rdi, %r14
    jne     .Lrow_A

    /* ============================================================
     * Step 2: x = x + beta * A^T * y
     * ============================================================ */
    vmovsd  %xmm1, %xmm7
    vbroadcastsd %xmm7, %ymm7           /* ymm7 = beta */

    xorq    %r14, %r14                  /* row index r */
    movq    %rsi, %r13                  /* r13 = A base */

.Lrow_ATy:
    /* t = beta * y[r] */
    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2         /* beta * y[r] */
    vbroadcastsd %xmm2, %ymm2           /* ymm2 = t */

    xorq    %rax, %rax
    testq   %r15, %r15
    je      .Lscalar_tail_ATy

.Lvec_ATy:
    vmovupd (%r13,%rax,8), %ymm3        /* A[r][c:c+3] */
    vmovupd (%r11,%rax,8), %ymm4        /* x[c:c+3] */
    vmulpd  %ymm2, %ymm3, %ymm3         /* t * A[r][c:c+3] */
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)        /* store x */
    addq    $4, %rax
    cmpq    %r15, %rax
    jne     .Lvec_ATy

.Lscalar_tail_ATy:
    cmpq    %rdi, %rax
    jge     .Lrow_done_ATy

.Lscalar_ATy:
    movsd   (%r13,%rax,8), %xmm3        /* A[r][c] */
    mulsd   %xmm2, %xmm3                /* t * A[r][c] */
    movsd   (%r11,%rax,8), %xmm4        /* x[c] */
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r11,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lscalar_ATy

.Lrow_done_ATy:
    leaq    (%r13,%rdi,8), %r13         /* next row */
    incq    %r14
    cmpq    %rdi, %r14
    jne     .Lrow_ATy

    /* ============================================================
     * Step 3: x = x + z
     * ============================================================ */
    xorq    %rax, %rax
    testq   %r15, %r15
    je      .Lscalar_tail_xz

.Lvec_xz:
    vmovupd (%r12,%rax,8), %ymm2        /* z */
    vmovupd (%r11,%rax,8), %ymm3        /* x */
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jne     .Lvec_xz

.Lscalar_tail_xz:
    cmpq    %rdi, %rax
    jge     .Ldone_xz

.Lscalar_xz:
    movsd   (%r12,%rax,8), %xmm2
    movsd   (%r11,%rax,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lscalar_xz

.Ldone_xz:

    /* ============================================================
     * Step 4: w = w + alpha * A * x
     * ============================================================ */
    xorq    %r14, %r14                  /* row index i */
    movq    %rsi, %r13                  /* r13 = A base */

.Lrow_Ax:
    vxorpd  %ymm2, %ymm2, %ymm2         /* vector accumulator */
    vxorpd  %xmm4, %xmm4, %xmm4         /* scalar accumulator */

    xorq    %rax, %rax
    testq   %r15, %r15
    je      .Lscalar_tail_Ax

.Lvec_Ax:
    vmovupd (%r13,%rax,8), %ymm3        /* A[i][j:j+3] */
    vmovupd (%r11,%rax,8), %ymm5        /* x[j:j+3] */
    vmulpd  %ymm3, %ymm5, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r15, %rax
    jne     .Lvec_Ax

.Lscalar_tail_Ax:
    cmpq    %rdi, %rax
    jge     .Lreduce_Ax

.Lscalar_Ax:
    movsd   (%r13,%rax,8), %xmm3        /* A[i][j] */
    mulsd   (%r11,%rax,8), %xmm3        /* * x[j] */
    addsd   %xmm3, %xmm4
    incq    %rax
    cmpq    %rdi, %rax
    jne     .Lscalar_Ax

.Lreduce_Ax:
    /* horizontal sum of ymm2 -> xmm3 */
    vhaddpd %ymm2, %ymm2, %ymm2         /* each 128-bit lane: [d0+d1, d2+d3] */
    vextractf128 $0, %ymm2, %xmm3       /* low 128 = [d0+d1, d2+d3] */
    vhaddpd %xmm3, %xmm3, %xmm3         /* xmm3 = [sum, sum] */
    addsd   %xmm4, %xmm3                /* add scalar tail */

    /* multiply by alpha and add to w[i] */
    mulsd   %xmm0, %xmm3                /* alpha * dot */
    addsd   (%r10,%r14,8), %xmm3        /* + w[i] */
    movsd   %xmm3, (%r10,%r14,8)        /* store w[i] */

    leaq    (%r13,%rdi,8), %r13         /* next row */
    incq    %r14
    cmpq    %rdi, %r14
    jne     .Lrow_Ax

    /* ---------- epilogue ---------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
