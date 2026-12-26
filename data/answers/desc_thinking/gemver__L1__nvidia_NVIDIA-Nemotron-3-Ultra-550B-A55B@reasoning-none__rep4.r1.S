#include <linux/errno.h>
#include <linux/unistd.h>

.text
.global gemver
.type gemver, @function
gemver:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    /* Stack is now 16-byte aligned (6 pushes * 8 = 48, plus ret addr = 8, total 56) */
    /* Arguments on stack start at 56(%rsp) */

    /* Argument mapping (System V AMD64 ABI) */
    /* rdi = n, rsi = alpha, rdx = beta */
    /* rcx = A, r8 = u1, r9 = v1 */
    /* Stack: 56(%rsp)=u2, 64(%rsp)=v2, 72(%rsp)=w, 80(%rsp)=x, 88(%rsp)=y, 96(%rsp)=z */

    movq %rdi, %rbp          /* n */
    movq %rcx, %r12          /* A */
    movq %r8, %r13           /* u1 */
    movq %r9, %r14           /* v1 */
    movq 56(%rsp), %r15      /* u2 */
    movq 64(%rsp), %rbx      /* v2 */
    movq 72(%rsp), %r8       /* w */
    movq 80(%rsp), %r9       /* x */
    movq 88(%rsp), %r10      /* y */
    movq 96(%rsp), %r11      /* z */

    movsd %xmm0, -8(%rsp)    /* alpha */
    movsd %xmm1, -16(%rsp)   /* beta */

    testq %rbp, %rbp
    jle .Lexit

    /* ------------------------------------------------------------------ *
     * Phase 1: A += u1*v1^T + u2*v2^T                                    *
     * ------------------------------------------------------------------ */
    xorq %rax, %rax          /* i = 0 */
.Louter1:
    /* Load u1[i] and u2[i] */
    movsd (%r13,%rax,8), %xmm2   /* u1[i] */
    movsd (%r15,%rax,8), %xmm3   /* u2[i] */

    /* Broadcast to YMM */
    vbroadcastsd %xmm2, %ymm4
    vbroadcastsd %xmm3, %ymm5

    leaq (%r12,%rax,8), %rcx     /* A[i] base */
    xorq %rdx, %rdx              /* j = 0 */

    /* Vectorized inner loop (4 doubles per iteration) */
.Linner1_vec:
    cmpq %rbp, %rdx
    jge .Linner1_scalar

    vmovupd (%r14,%rdx,8), %ymm0      /* v1[j:j+3] */
    vmovupd (%rbx,%rdx,8), %ymm1      /* v2[j:j+3] */

    vmulpd %ymm4, %ymm0, %ymm0        /* u1[i]*v1 */
    vmulpd %ymm5, %ymm1, %ymm1        /* u2[i]*v2 */

    vaddpd %ymm0, %ymm1, %ymm0        /* u1*v1 + u2*v2 */

    vaddpd (%rcx,%rdx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rdx,8)

    addq $4, %rdx
    jmp .Linner1_vec

.Linner1_scalar:
    /* Remainder loop */
    cmpq %rbp, %rdx
    jge .Lnext_row1

    movsd (%r14,%rdx,8), %xmm0
    mulsd %xmm2, %xmm0
    movsd (%rbx,%rdx,8), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    addsd (%rcx,%rdx,8), %xmm0
    movsd %xmm0, (%rcx,%rdx,8)
    incq %rdx
    jmp .Linner1_scalar

.Lnext_row1:
    incq %rax
    cmpq %rbp, %rax
    jl .Louter1

    /* ------------------------------------------------------------------ *
     * Phase 2: x += beta * A^T * y + z                                    *
     * ------------------------------------------------------------------ */
    /* Load beta */
    movsd -16(%rsp), %xmm4
    vbroadcastsd %xmm4, %ymm4

    xorq %rax, %rax          /* j = 0 */
.Louter2:
    /* Load y[j] */
    movsd (%r10,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm5
    vmulpd %ymm4, %ymm5, %ymm5       /* beta * y[j] */

    leaq (%r12,%rax,8), %rcx         /* A[j] base (row j) */
    xorq %rdx, %rdx                  /* i = 0 */

.Linner2_vec:
    cmpq %rbp, %rdx
    jge .Linner2_scalar

    vmovupd (%rcx,%rdx,8), %ymm0     /* A[j][i:i+3] (row-major) */
    vmulpd %ymm5, %ymm0, %ymm0       /* beta*y[j]*A[j][i] */
    vaddpd (%r9,%rdx,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdx,8)      /* x[i] += ... */

    addq $4, %rdx
    jmp .Linner2_vec

.Linner2_scalar:
    cmpq %rbp, %rdx
    jge .Lnext_row2

    movsd (%rcx,%rdx,8), %xmm0
    mulsd %xmm5, %xmm0
    addsd (%r9,%rdx,8), %xmm0
    movsd %xmm0, (%r9,%rdx,8)
    incq %rdx
    jmp .Linner2_scalar

.Lnext_row2:
    incq %rax
    cmpq %rbp, %rax
    jl .Louter2

    /* Add z to x */
    xorq %rax, %rax
.Ladd_z:
    cmpq %rbp, %rax
    jge .Lphase3
    movsd (%r11,%rax,8), %xmm0
    addsd (%r9,%rax,8), %xmm0
    movsd %xmm0, (%r9,%rax,8)
    incq %rax
    jmp .Ladd_z

    /* ------------------------------------------------------------------ *
     * Phase 3: w += alpha * A * x                                         *
     * ------------------------------------------------------------------ */
.Lphase3:
    movsd -8(%rsp), %xmm4
    vbroadcastsd %xmm4, %ymm4        /* alpha */

    xorq %rax, %rax                  /* i = 0 */
.Louter3:
    vxorpd %ymm5, %ymm5, %ymm5       /* accumulator = 0 */
    xorq %rdx, %rdx                  /* j = 0 */

    leaq (%r12,%rax,8), %rcx         /* A[i] base */

.Linner3_vec:
    cmpq %rbp, %rdx
    jge .Linner3_scalar

    vmovupd (%rcx,%rdx,8), %ymm0     /* A[i][j:j+3] */
    vmovupd (%r9,%rdx,8), %ymm1      /* x[j:j+3] */
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm5, %ymm5

    addq $4, %rdx
    jmp .Linner3_vec

.Linner3_scalar:
    cmpq %rbp, %rdx
    jge .Lstore_w

    movsd (%rcx,%rdx,8), %xmm0
    mulsd (%r9,%rdx,8), %xmm0
    addsd %xmm0, %xmm5
    incq %rdx
    jmp .Linner3_scalar

.Lstore_w:
    /* Horizontal sum of ymm5 */
    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm5, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    mulsd %xmm4, %xmm0               /* alpha * sum */
    addsd (%r8,%rax,8), %xmm0        /* w[i] += ... */
    movsd %xmm0, (%r8,%rax,8)

    incq %rax
    cmpq %rbp, %rax
    jl .Louter3

.Lexit:
    /* Epilogue */
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
