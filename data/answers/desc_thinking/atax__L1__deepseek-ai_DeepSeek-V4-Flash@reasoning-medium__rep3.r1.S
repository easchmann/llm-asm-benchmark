/* atax.s - x86-64 AVX2 implementation of atax */
.text
.globl atax
.type atax, @function

atax:
    /* Save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Load arguments into callee-saved registers */
    movq %rdi, %r12        /* m */
    movq %rsi, %r13        /* n */
    movq %rdx, %r14        /* A */
    movq %rcx, %r15        /* x */
    movq %r8, %rbx         /* y */
    movq %r9, %rbp         /* tmp */

    /* Zero out y[0..n-1] */
    xorl %r10d, %r10d      /* j = 0 */
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_vec_loop:
    leaq 4(%r10), %r11
    cmpq %r13, %r11
    jg   .Lzero_scalar_start
    vmovupd %ymm0, (%rbx,%r10,8)
    addq $4, %r10
    jmp .Lzero_vec_loop
.Lzero_scalar_start:
    cmpq %r13, %r10
    jge  .Lzero_done
.Lzero_scalar:
    movq $0, (%rbx,%r10,8)
    incq %r10
    cmpq %r13, %r10
    jl .Lzero_scalar
.Lzero_done:

    /* Outer loop over rows i = 0 .. m-1 */
    xorl %r8d, %r8d        /* i = 0 */
.Louter_loop:
    cmpq %r12, %r8
    jge .Ldone

    /* Compute row pointer A + i*n in r11 */
    movq %r8, %rax
    imulq %r13, %rax       /* i*n */
    leaq (%r14,%rax,8), %r11   /* r11 = A + i*n*8 */

    /* ---------- Compute tmp[i] = sum_j A[i,j]*x[j] ---------- */
    /* Initialize four accumulators */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorl %r10d, %r10d      /* j = 0 */

    /* Process 16 doubles at a time */
.Ldot_loop16:
    leaq 16(%r10), %r9
    cmpq %r13, %r9
    jg   .Ldot_loop4
    vmovupd (%r11,%r10,8), %ymm4
    vmovupd 32(%r11,%r10,8), %ymm5
    vmovupd 64(%r11,%r10,8), %ymm6
    vmovupd 96(%r11,%r10,8), %ymm7
    vmovupd (%r15,%r10,8), %ymm8
    vmovupd 32(%r15,%r10,8), %ymm9
    vmovupd 64(%r15,%r10,8), %ymm10
    vmovupd 96(%r15,%r10,8), %ymm11
    vmulpd %ymm8, %ymm4, %ymm4
    vmulpd %ymm9, %ymm5, %ymm5
    vmulpd %ymm10, %ymm6, %ymm6
    vmulpd %ymm11, %ymm7, %ymm7
    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm7, %ymm3, %ymm3
    addq $16, %r10
    jmp .Ldot_loop16

    /* Process 4 doubles at a time */
.Ldot_loop4:
    leaq 4(%r10), %r9
    cmpq %r13, %r9
    jg   .Ldot_scalar_start
    vmovupd (%r11,%r10,8), %ymm4
    vmovupd (%r15,%r10,8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $4, %r10
    jmp .Ldot_loop4

.Ldot_scalar_start:
    /* Handle remaining 1-3 elements */
    vxorpd %xmm6, %xmm6, %xmm6   /* scalar accumulator = 0 */
.Ldot_scalar:
    cmpq %r13, %r10
    jge  .Ldot_done
    vmovsd (%r11,%r10,8), %xmm4
    vmovsd (%r15,%r10,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6
    incq %r10
    jmp .Ldot_scalar

.Ldot_done:
    /* Horizontal sum of accumulators */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* Add scalar remainder */
    vaddsd %xmm6, %xmm0, %xmm0
    /* Store tmp[i] */
    vmovsd %xmm0, (%rbp,%r8,8)

    /* ---------- Update y[j] += A[i,j]*tmp[i] ---------- */
    /* Broadcast tmp[i] to all lanes */
    vbroadcastsd (%rbp,%r8,8), %ymm5

    xorl %r10d, %r10d      /* j = 0 */

.Lupdate_loop4:
    leaq 4(%r10), %r9
    cmpq %r13, %r9
    jg   .Lupdate_scalar_start
    vmovupd (%r11,%r10,8), %ymm4
    vmulpd %ymm5, %ymm4, %ymm4
    vmovupd (%rbx,%r10,8), %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rbx,%r10,8)
    addq $4, %r10
    jmp .Lupdate_loop4

.Lupdate_scalar_start:
    cmpq %r13, %r10
    jge  .Lupdate_done
.Lupdate_scalar:
    vmovsd (%r11,%r10,8), %xmm4
    vmovsd (%rbx,%r10,8), %xmm6
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6
    vmovsd %xmm6, (%rbx,%r10,8)
    incq %r10
    cmpq %r13, %r10
    jl .Lupdate_scalar
.Lupdate_done:

    /* Next row */
    incq %r8
    jmp .Louter_loop

.Ldone:
    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
.section .note.GNU-stack,"",@progbits
