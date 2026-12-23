/* gesummv: y = alpha * A * x + beta * B * x
   AT&T syntax, x86-64, System V calling convention.
   n >= 1. A, B row-major. tmp is unused. */
.section .text
.globl gesummv
.type gesummv, @function

gesummv:
    /* Save callee-saved registers and reserve space for alpha/beta. */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    movsd %xmm0, (%rsp)     /* alpha */
    movsd %xmm1, 8(%rsp)    /* beta  */

    /* Copy arguments to stable registers. */
    mov %rdi, %r10          /* n */
    mov %rsi, %r11          /* A */
    mov %rdx, %r12          /* B */
    mov %rcx, %r13          /* tmp (unused) */
    mov %r8, %r14           /* x */
    mov %r9, %r15           /* y */

    xor %ebx, %ebx          /* i = 0 */

.Louter:
    cmp %r10, %rbx
    jge .Ldone

    /* Compute row pointers A + i*n*8, B + i*n*8. */
    mov %rbx, %rdi
    imul %r10, %rdi         /* rdi = i*n */
    lea (%r11,%rdi,8), %rsi /* rsi = A + i*n*8 */
    lea (%r12,%rdi,8), %rdx /* rdx = B + i*n*8 */

    /* Zero vector accumulators for sumA and sumB. */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    xor %ecx, %ecx          /* j = 0 */

.Lmain_loop:
    /* If n - j < 4, go to remainder handling. */
    mov %r10, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jl .Lafter_main

    /* Process 4 elements: j, j+1, j+2, j+3 */
    vmovupd (%r14,%rcx,8), %ymm2   /* x[j..j+3] */
    vmovupd (%rsi,%rcx,8), %ymm3   /* A[i*n+j..j+3] */
    vmovupd (%rdx,%rcx,8), %ymm4   /* B[i*n+j..j+3] */

    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0     /* sumA += A * x */
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1     /* sumB += B * x */

    add $4, %rcx
    jmp .Lmain_loop

.Lafter_main:
    /* Handle remaining 0..3 elements in scalar manner. */
    vxorpd %xmm5, %xmm5, %xmm5     /* sumA_rem = 0 */
    vxorpd %xmm6, %xmm6, %xmm6     /* sumB_rem = 0 */
    cmp %r10, %rcx
    jge .Lrem_done

.Lrem_loop:
    vmovsd (%r14,%rcx,8), %xmm2    /* x[j] */
    vmovsd (%rsi,%rcx,8), %xmm3    /* A[i*n+j] */
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm3, %xmm5, %xmm5     /* sumA_rem += A*x */
    vmovsd (%rdx,%rcx,8), %xmm4    /* B[i*n+j] */
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm6, %xmm6     /* sumB_rem += B*x */
    inc %rcx
    cmp %r10, %rcx
    jl .Lrem_loop

.Lrem_done:
    /* Horizontal reduce vector accumulators to scalars. */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    /* xmm0[0] = sumA_vec */

    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1    /* xmm1[0] = sumB_vec */

    /* Add remainder contributions. */
    vaddsd %xmm5, %xmm0, %xmm0     /* total sumA = sumA_vec + sumA_rem */
    vaddsd %xmm6, %xmm1, %xmm1     /* total sumB = sumB_vec + sumB_rem */

    /* Compute y[i] = alpha*sumA + beta*sumB */
    movsd (%rsp), %xmm2            /* alpha */
    movsd 8(%rsp), %xmm3           /* beta  */
    mulsd %xmm0, %xmm2             /* alpha * sumA */
    mulsd %xmm1, %xmm3             /* beta  * sumB */
    addsd %xmm2, %xmm3             /* y[i] */
    movsd %xmm3, (%r15,%rbx,8)     /* store y[i] */

    inc %rbx
    jmp .Louter

.Ldone:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size gesummv, .-gesummv
