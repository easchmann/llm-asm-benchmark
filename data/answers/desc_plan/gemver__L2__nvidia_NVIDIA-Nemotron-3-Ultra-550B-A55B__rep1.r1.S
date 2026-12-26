/* gemver.S - x86-64 AVX2 implementation of gemver kernel */
#include <linux/unistd.h>

.text
.global gemver
.type gemver, @function

gemver:
    /* ---------- Prologue: save callee-saved registers ---------- */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---------- Move arguments into registers ---------- */
    mov     %rdi, %r12          /* R12 = n (original n, kept throughout) */
    mov     %rsi, %r13          /* R13 = A (base) */
    mov     %rdx, %r14          /* R14 = u1 */
    mov     %rcx, %r15          /* R15 = v1 */
    mov     %r8,  %rbx          /* RBX = u2 */
    mov     %r9,  %rbp          /* RBP = v2 */

    /* Keep alpha, beta in XMM6, XMM7 */
    vmovsd  %xmm0, %xmm6        /* XMM6 = alpha */
    vmovsd  %xmm1, %xmm7        /* XMM7 = beta */

    /* ---------- Load w, x, y, z from stack into registers ---------- */
    /* Stack after 6 pushes: 48 bytes used. Arguments on stack start at 48(%rsp) */
    /* 48(%rsp) = w, 56(%rsp) = x, 64(%rsp) = y, 72(%rsp) = z */
    mov     48(%rsp), %rax      /* w */
    mov     56(%rsp), %rcx      /* x */
    mov     64(%rsp), %rdx      /* y */
    mov     72(%rsp), %rsi      /* z */

    /* ---------- Allocate spill area and store w, x, y, z ---------- */
    sub     $56, %rsp           /* allocate spill area (56 bytes) */
    mov     %rax, 0(%rsp)       /* spill w */
    mov     %rcx, 8(%rsp)       /* spill x */
    mov     %rdx, 16(%rsp)      /* spill y */
    mov     %rsi, 24(%rsp)      /* spill z */

    /* ---------- Compute n8, n4_div4, n4, save original n ---------- */
    mov     %r12, 48(%rsp)      /* save original n at 48(%rsp) */
    mov     %r12, %rsi
    shl     $3, %rsi            /* RSI = n*8 = row stride in bytes (n8) */
    mov     %r12, %rax
    shr     $2, %rax            /* RAX = n/4 */
    mov     %rax, 32(%rsp)      /* spill n4_div4 */
    mov     %r12, %rax
    and     $~3, %rax           /* RAX = n4 */
    mov     %rax, 40(%rsp)      /* spill n4 */
    /* R12 still holds original n */

    /* ================================================================
     * STEP 1: A = A + u1*v1^T + u2*v2^T
     * ================================================================ */
    /* Registers:
     *   R12 = n (original)
     *   R13 = A base
     *   R14 = u1 base
     *   R15 = v1 base
     *   RBX = u2 base
     *   RBP = v2 base
     *   RSI = n8 (row stride)
     *   RAX = outer loop index i
     *   RDI = row_A
     *   R8  = A_ptr
     *   RDX = v1_ptr
     *   RCX = v2_ptr
     *   R9  = vector loop counter
     *   R11 = scalar loop index j / temp
     *   XMM0 = u1[i], XMM1 = u2[i]
     *   YMM0 = broadcast u1[i], YMM1 = broadcast u2[i]
     */
    xor     %rax, %rax          /* i = 0 */
.L_step1_outer:
    /* row_A = A + i * n8 */
    mov     %rax, %rdi
    imul    %rsi, %rdi          /* RDI = i * n8 */
    add     %r13, %rdi          /* RDI = row_A */

    /* Load u1[i], u2[i] using temp register for address */
    lea     (%r14,%rax,8), %r11
    vmovsd  (%r11), %xmm0
    lea     (%rbx,%rax,8), %r11
    vmovsd  (%r11), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    /* Initialize inner loop pointers */
    mov     %r15, %rdx          /* v1_ptr = v1 */
    mov     %rbp, %rcx          /* v2_ptr = v2 */
    mov     %rdi, %r8           /* A_ptr = row_A */
    mov     32(%rsp), %r9       /* counter = n4_div4 */

    /* Zero vector accumulator for FMA */
    vxorpd  %ymm4, %ymm4, %ymm4

    /* ---- Vector inner loop (4 doubles per iteration) ---- */
    test    %r9, %r9
    jz      .L_step1_scalar
.L_step1_vec:
    vmovupd (%rdx), %ymm2
    vmovupd (%rcx), %ymm3
    vfmadd231pd %ymm2, %ymm0, %ymm4   /* YMM4 = u1[i]*v1 */
    vfmadd231pd %ymm3, %ymm1, %ymm4   /* YMM4 += u2[i]*v2 */
    vaddpd  (%r8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8)
    vxorpd  %ymm4, %ymm4, %ymm4       /* reset accumulator for next iteration */
    add     $32, %rdx
    add     $32, %rcx
    add     $32, %r8
    dec     %r9
    jnz     .L_step1_vec

    /* ---- Scalar remainder loop ---- */
.L_step1_scalar:
    mov     40(%rsp), %r11      /* j = n4 */
    mov     48(%rsp), %r10      /* R10 = original n */
    cmp     %r10, %r11
    jge     .L_step1_next_i
.L_step1_scalar_loop:
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rcx), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%r8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    add     $8, %rdx
    add     $8, %rcx
    add     $8, %r8
    inc     %r11
    cmp     %r10, %r11
    jl      .L_step1_scalar_loop

.L_step1_next_i:
    inc     %rax
    cmp     %r12, %rax
    jl      .L_step1_outer

    /* ================================================================
     * STEP 2: x = x + beta * A^T * y + z
     * ================================================================ */
    /* Reload x, y, z from spill area */
    mov     8(%rsp), %r9        /* R9 = x base */
    mov     16(%rsp), %r10      /* R10 = y base */
    mov     24(%rsp), %r11      /* R11 = z base */

    /* Registers:
     *   R12 = n
     *   R13 = A base
     *   RSI = n8
     *   RAX = outer loop index j (0..n-1)
     *   RDI = row_A = A + j*n8
     *   RDX = A_ptr (scans row j)
     *   RCX = x_ptr (scans x)
     *   R8  = vector loop counter
     *   XMM0 = beta * y[j] (broadcast to YMM0)
     *   XMM7 = beta
     */
    xor     %rax, %rax          /* j = 0 */
.L_step2_outer:
    /* row_A = A + j * n8 */
    mov     %rax, %rdi
    imul    %rsi, %rdi
    add     %r13, %rdi          /* RDI = row_A */

    /* Load y[j], compute beta*y[j], broadcast */
    vmovsd  (%r10,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Initialize inner loop pointers */
    mov     %rdi, %rdx          /* A_ptr = row_A */
    mov     %r9, %rcx           /* x_ptr = x */
    mov     32(%rsp), %r8       /* counter = n4_div4 */

    /* ---- Vector inner loop (i = 0..n4-1 step 4) ---- */
    test    %r8, %r8
    jz      .L_step2_scalar
.L_step2_vec:
    vmovupd (%rdx), %ymm1       /* load A[4] */
    vmovupd (%rcx), %ymm2       /* load x[4] */
    vfmadd231pd %ymm1, %ymm0, %ymm2   /* x += beta*yj * A */
    vmovupd %ymm2, (%rcx)
    add     $32, %rdx
    add     $32, %rcx
    dec     %r8
    jnz     .L_step2_vec

    /* ---- Scalar remainder loop ---- */
.L_step2_scalar:
    mov     40(%rsp), %rdi      /* i = n4 */
    cmp     %r12, %rdi
    jge     .L_step2_next_j
.L_step2_scalar_loop:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)
    add     $8, %rdx
    add     $8, %rcx
    inc     %rdi
    cmp     %r12, %rdi
    jl      .L_step2_scalar_loop

.L_step2_next_j:
    inc     %rax
    cmp     %r12, %rax
    jl      .L_step2_outer

    /* ---- Add z to x (vectorized + scalar) ---- */
    mov     %r9, %rcx           /* x_ptr = x */
    mov     %r11, %rdx          /* z_ptr = z */
    mov     32(%rsp), %r8       /* counter = n4_div4 */
    test    %r8, %r8
    jz      .L_step2_addz_scalar
.L_step2_addz_vec:
    vmovupd (%rdx), %ymm0
    vaddpd  (%rcx), %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add     $32, %rcx
    add     $32, %rdx
    dec     %r8
    jnz     .L_step2_addz_vec
.L_step2_addz_scalar:
    mov     40(%rsp), %rdi      /* i = n4 */
    cmp     %r12, %rdi
    jge     .L_step2_done
.L_step2_addz_scalar_loop:
    vmovsd  (%rdx), %xmm0
    vaddsd  (%rcx), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    add     $8, %rcx
    add     $8, %rdx
    inc     %rdi
    cmp     %r12, %rdi
    jl      .L_step2_addz_scalar_loop

.L_step2_done:

    /* ================================================================
     * STEP 3: w = w + alpha * A * x
     * ================================================================ */
    /* Reload w, x from spill area */
    mov     0(%rsp), %r8        /* R8 = w base */
    mov     8(%rsp), %r9        /* R9 = x base (already in R9) */

    /* Registers:
     *   R12 = n
     *   R13 = A base
     *   RSI = n8
     *   RAX = outer loop index i (0..n-1)
     *   RDI = row_A = A + i*n8
     *   RDX = A_ptr
     *   RCX = x_ptr
     *   R10 = vector loop counter
     *   R11 = scalar loop index j
     *   YMM0 = vector accumulator
     *   XMM3 = scalar accumulator
     *   XMM6 = alpha
     */
    xor     %rax, %rax          /* i = 0 */
.L_step3_outer:
    /* row_A = A + i * n8 */
    mov     %rax, %rdi
    imul    %rsi, %rdi
    add     %r13, %rdi          /* RDI = row_A */

    vxorpd  %ymm0, %ymm0, %ymm0     /* vector acc = 0 */
    vxorpd  %xmm3, %xmm3, %xmm3     /* scalar acc = 0 */

    mov     %rdi, %rdx          /* A_ptr = row_A */
    mov     %r9, %rcx           /* x_ptr = x */
    mov     32(%rsp), %r10      /* counter = n4_div4 */

    /* ---- Vector inner loop (j = 0..n4-1 step 4) ---- */
    test    %r10, %r10
    jz      .L_step3_scalar
.L_step3_vec:
    vmovupd (%rdx), %ymm1       /* load A[4] */
    vmovupd (%rcx), %ymm2       /* load x[4] */
    vfmadd231pd %ymm1, %ymm2, %ymm0   /* acc += A * x */
    add     $32, %rdx
    add     $32, %rcx
    dec     %r10
    jnz     .L_step3_vec

    /* ---- Scalar remainder loop ---- */
.L_step3_scalar:
    mov     40(%rsp), %r11      /* j = n4 */
    cmp     %r12, %r11
    jge     .L_step3_reduce
.L_step3_scalar_loop:
    vmovsd  (%rdx), %xmm1
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    add     $8, %rdx
    add     $8, %rcx
    inc     %r11
    cmp     %r12, %r11
    jl      .L_step3_scalar_loop

    /* ---- Horizontal reduction of YMM0 + XMM3 ---- */
.L_step3_reduce:
    vextractf128 $1, %ymm0, %xmm4   /* high 128 bits */
    vaddpd  %xmm4, %xmm0, %xmm0     /* low + high -> 4 elements in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] += xmm0[1], xmm0[1] += xmm0[3]? Actually: xmm0[0]=a0+a1, xmm0[1]=a2+a3 */
    vhaddpd %xmm0, %xmm0, %xmm0     /* xmm0[0] = total sum of 4 elements */
    vaddsd  %xmm3, %xmm0, %xmm0     /* add scalar part */
    vmulsd  %xmm6, %xmm0, %xmm0     /* multiply by alpha */
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0  /* add w[i] */
    vmovsd  %xmm0, (%r8,%rax,8)         /* store w[i] */

    inc     %rax
    cmp     %r12, %rax
    jl      .L_step3_outer

    /* ================================================================
     * EPILOGUE
     * ================================================================ */
    add     $56, %rsp           /* release spill area */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size gemver, .-gemver
