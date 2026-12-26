.section .text
.balign 32
.globl atax
.type atax, @function
atax:
    /* Prologue */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Arguments:
     * rdi = m
     * rsi = n
     * rdx = A (const double*)
     * rcx = x (const double*)
     * r8  = y (double*)
     * r9  = tmp (double*)
     */
    movq %rdi, %r11       /* %r11 = m */
    movq %rsi, %r10       /* %r10 = n */
    movq %rdx, %r12       /* %r12 = A */
    movq %rcx, %r13       /* %r13 = x */
    movq %r8,  %r14       /* %r14 = y */
    movq %r9,  %r15       /* %r15 = tmp */

    /* 1) Zero y[0..n-1] */
    testq %r10, %r10
    jle   .Lzero_done
    xorl %eax, %eax
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero_y_vec:
    cmpq $4, %r10
    jl   .Lzero_y_scalar
    vmovupd %ymm0, (%r14)
    addq $32, %r14
    subq $4, %r10
    jmp .Lzero_y_vec
.Lzero_y_scalar:
    testq %r10, %r10
    je   .Lzero_done
    vmovsd %xmm0, (%r14)
    addq $8, %r14
    decq %r10
    jmp .Lzero_y_scalar
.Lzero_done:

    /* Restore pointers */
    movq %r8,  %r14       /* y */
    movq %r11, %r11       /* m (unchanged) */
    movq %r10, %rcx       /* n (now zero, need original) */
    /* We lost original n in %r10. Use saved copy from stack? Simpler: reload from arg */
    movq %rsi, %r10       /* %r10 = n */

    /* 2) Main loop over i = 0..m-1 */
    xorq %rax, %rax       /* i = 0 */
.Louter:
    cmpq %r11, %rax
    jge  .Louter_done

    /* tmp[i] = 0 */
    vxorpd %ymm1, %ymm1, %ymm1   /* ymm1 = tmp_val (broadcast later) */
    vxorpd %ymm2, %ymm2, %ymm2   /* ymm2 = accumulator for tmp[i] */

    /* Inner loop j=0..n-1: tmp[i] += A[i*n+j] * x[j] */
    /* Compute row base = A + i*n */
    movq %rax, %rdi
    imulq %r10, %rdi           /* %rdi = i * n */
    leaq (%r12,%rdi,8), %rdi   /* %rdi = &A[i*n] */

    xorq %rdx, %rdx            /* j = 0 */
.Linner1:
    cmpq %r10, %rdx
    jge  .Linner1_done

    /* Vectorized: process 4 doubles per iteration */
    cmpq $4, %r10
    jl   .Linner1_scalar_entry
    subq $3, %r10              /* adjust limit for vector loop */
.Linner1_vec:
    cmpq %r10, %rdx
    jge  .Linner1_vec_done

    vmovupd (%r13,%rdx,8), %ymm3       /* load x[j..j+3] */
    vmovupd (%rdi,%rdx,8), %ymm4       /* load A[i*n+j..j+3] */
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq $4, %rdx
    jmp .Linner1_vec
.Linner1_vec_done:
    addq $3, %r10              /* restore n */
.Linner1_scalar_entry:
    /* Scalar cleanup */
    cmpq %r10, %rdx
    jge  .Linner1_done
    vmovsd (%r13,%rdx,8), %xmm3
    vmovsd (%rdi,%rdx,8), %xmm4
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    incq %rdx
    jmp .Linner1_scalar_entry
.Linner1_done:

    /* Horizontal sum of ymm2 -> tmp_val */
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vmovsd %xmm2, (%r15,%rax,8)   /* tmp[i] = sum */

    /* Broadcast tmp[i] to ymm1 for next loop */
    vbroadcastsd (%r15,%rax,8), %ymm1

    /* Second inner loop: y[j] += A[i*n+j] * tmp[i] */
    xorq %rdx, %rdx            /* j = 0 */
.Linner2:
    cmpq %r10, %rdx
    jge  .Linner2_done

    cmpq $4, %r10
    jl   .Linner2_scalar_entry
    subq $3, %r10
.Linner2_vec:
    cmpq %r10, %rdx
    jge  .Linner2_vec_done

    vmovupd (%rdi,%rdx,8), %ymm3       /* load A[i*n+j..j+3] */
    vmulpd %ymm1, %ymm3, %ymm3         /* multiply by tmp[i] */
    vaddpd (%r14,%rdx,8), %ymm3, %ymm3 /* y[j..j+3] += ... */
    vmovupd %ymm3, (%r14,%rdx,8)
    addq $4, %rdx
    jmp .Linner2_vec
.Linner2_vec_done:
    addq $3, %r10
.Linner2_scalar_entry:
    cmpq %r10, %rdx
    jge  .Linner2_done
    vmovsd (%rdi,%rdx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd (%r14,%rdx,8), %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%rdx,8)
    incq %rdx
    jmp .Linner2_scalar_entry
.Linner2_done:

    incq %rax
    jmp .Louter
.Louter_done:

    /* Epilogue */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size atax, .-atax
