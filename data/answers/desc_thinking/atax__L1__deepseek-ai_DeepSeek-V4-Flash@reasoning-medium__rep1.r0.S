/* atax.S - x86-64 implementation of atax() */
.text
.globl atax
.type atax, @function

atax:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp          /* align stack to 16 bytes */

    /* Move arguments to callee-saved registers */
    movq %rdi, %r12        /* m */
    movq %rsi, %r13        /* n */
    movq %rdx, %r14        /* A */
    movq %rcx, %r10        /* x (caller-saved, but we don't call other functions) */
    movq %r8,  %r11        /* y */
    movq %r9,  %r15        /* tmp */

    /* 1. Zero out y[] */
    movq %r13, %rcx        /* n */
    movq %r11, %rdi        /* pointer to y */

    /* vectorized zeroing (4 doubles per iteration) */
    movq %rcx, %rdx
    shrq $2, %rdx          /* number of 4-element blocks */
    testq %rdx, %rdx
    jz .Lzero_rem
.Lzero_vec:
    vpxor %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rdi)
    addq $32, %rdi
    decq %rdx
    jnz .Lzero_vec
.Lzero_rem:
    andq $3, %rcx          /* remaining elements */
    jz .Lzero_done
.Lzero_rem_loop:
    vpxor %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 0(%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lzero_rem_loop
.Lzero_done:

    /* 2. Main loop over rows */
.Lrow_loop:
    testq %r12, %r12
    jz .Ldone

    /* 2.1 Compute tmp[i] = dot(A[i], x) */
    vpxor %ymm3, %ymm3, %ymm3      /* vector accumulator = 0 */
    vpxor %xmm5, %xmm5, %xmm5      /* scalar accumulator for remainder = 0 */

    movq %r14, %rdx                /* pA = row start */
    movq %r10, %rcx                /* pX = x */

    /* vector dot product */
    movq %r13, %rdi
    shrq $2, %rdi                  /* number of 4-element blocks */
    testq %rdi, %rdi
    jz .Ldot_rem_skip
.Ldot_vec:
    vmovupd 0(%rdx), %ymm0
    vmovupd 0(%rcx), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    addq $32, %rdx
    addq $32, %rcx
    decq %rdi
    jnz .Ldot_vec

.Ldot_rem_skip:
    /* scalar dot product for remaining elements (n % 4) */
    movq %r13, %rdi
    andq $3, %rdi
    testq %rdi, %rdi
    jz .Ldot_done
.Ldot_rem:
    vmovsd 0(%rdx), %xmm0
    vmovsd 0(%rcx), %xmm1
    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    addq $8, %rdx
    addq $8, %rcx
    decq %rdi
    jnz .Ldot_rem

.Ldot_done:
    /* reduce vector accumulator to scalar */
    vpermilpd $0b01, %ymm3, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vextractf128 $1, %ymm3, %xmm1
    vaddpd %xmm1, %xmm3, %xmm0      /* xmm0[0] = sum of all four lanes */
    vaddsd %xmm5, %xmm0, %xmm0      /* add scalar remainder */

    /* store tmp[i] */
    vmovsd %xmm0, 0(%r15)

    /* broadcast tmp[i] for y update */
    vbroadcastsd %xmm0, %ymm6      /* ymm6 = [tmp, tmp, tmp, tmp] */

    /* 2.2 Update y[] += A[i] * tmp[i] */
    movq %r14, %rdx                /* pA = row start */
    movq %r11, %rbx                /* pY = y start */

    /* vectorized update */
    movq %r13, %rdi
    shrq $2, %rdi                  /* number of 4-element blocks */
    testq %rdi, %rdi
    jz .Lupd_rem_skip
.Lupd_vec:
    vmovupd 0(%rbx), %ymm0         /* load y */
    vmovupd 0(%rdx), %ymm1         /* load A */
    vmulpd %ymm6, %ymm1, %ymm2     /* A * tmp */
    vaddpd %ymm0, %ymm2, %ymm0     /* y + A * tmp */
    vmovupd %ymm0, 0(%rbx)         /* store y */
    addq $32, %rdx
    addq $32, %rbx
    decq %rdi
    jnz .Lupd_vec

.Lupd_rem_skip:
    /* scalar update for remaining elements */
    movq %r13, %rdi
    andq $3, %rdi
    testq %rdi, %rdi
    jz .Lupd_done
.Lupd_rem:
    vmovsd 0(%rbx), %xmm0          /* y */
    vmovsd 0(%rdx), %xmm1          /* A */
    vmulsd %xmm1, %xmm6, %xmm2     /* A * tmp */
    vaddsd %xmm2, %xmm0, %xmm0     /* y + A * tmp */
    vmovsd %xmm0, 0(%rbx)
    addq $8, %rdx
    addq $8, %rbx
    decq %rdi
    jnz .Lupd_rem

.Lupd_done:
    /* move to next row */
    movq %r13, %rcx
    imulq $8, %rcx, %rcx           /* row stride in bytes = n * 8 */
    addq %rcx, %r14                /* A += stride */
    addq $8, %r15                  /* tmp++ */
    decq %r12                      /* --m */
    jmp .Lrow_loop

.Ldone:
    /* restore stack and return */
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size atax, .-atax
