/* gesummv - compute y = alpha*A*x + beta*B*x, with tmp as scratch */
.globl gesummv
.type gesummv, @function

.text
gesummv:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Move arguments to safe registers */
    mov     %rdi, %r15      /* n        */
    mov     %rsi, %rbx      /* A        */
    mov     %rdx, %rbp      /* B        */
    mov     %rcx, %r12      /* tmp      */
    mov     %r8,  %r13      /* x        */
    mov     %r9,  %r14      /* y        */

    /* Save alpha and beta in caller‑saved XMM registers */
    vmovsd  %xmm0, %xmm10   /* alpha    */
    vmovsd  %xmm1, %xmm11   /* beta     */

    /* r8 = i (row index) */
    xor     %r8, %r8

.Louter_loop:
    cmp     %r15, %r8
    jge     .Ldone

    /* Compute row offset = i * n  (stored in rax) */
    mov     %r8, %rax
    imul    %r15, %rax

    /* Row start pointers for A and B */
    lea     (%rbx, %rax, 8), %rsi   /* A_row = A + i*n*8 */
    lea     (%rbp, %rax, 8), %rdx   /* B_row = B + i*n*8 */

    /* j = 0 */
    xor     %rdi, %rdi

    /* Zero accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0     /* sumA */
    vxorpd  %ymm1, %ymm1, %ymm1     /* sumB */

.Lvec_loop:
    /* While j+4 <= n, process 4 elements at a time */
    mov     %rdi, %rax
    add     $4, %rax
    cmp     %r15, %rax
    jg      .Lvec_done

    vmovupd (%rsi,%rdi,8), %ymm2    /* A[j..j+3] */
    vmovupd (%rdx,%rdi,8), %ymm3    /* B[j..j+3] */
    vmovupd (%r13,%rdi,8), %ymm4    /* x[j..j+3] */

    vmulpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    add     $4, %rdi
    jmp     .Lvec_loop

.Lvec_done:
    /* Reduce 4 partial sums to one scalar per accumulator */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm0     /* xmm0 = (sum0+sum2, sum1+sum3) */
    vpermilpd $1, %xmm0, %xmm2      /* swap the two doubles */
    vaddsd  %xmm2, %xmm0, %xmm0     /* xmm0 = total sumA */

    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm1
    vpermilpd $1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1     /* xmm1 = total sumB */

.Lscalar_loop:
    /* Handle remaining 0..3 elements */
    cmp     %r15, %rdi
    jge     .Linner_done

    vmovsd  (%rsi,%rdi,8), %xmm2    /* A[j] */
    vmovsd  (%rdx,%rdi,8), %xmm3    /* B[j] */
    vmovsd  (%r13,%rdi,8), %xmm4    /* x[j] */

    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1

    inc     %rdi
    jmp     .Lscalar_loop

.Linner_done:
    /* Store tmp[i] = sumA */
    lea     (%r12,%r8,8), %rax
    vmovsd  %xmm0, (%rax)

    /* Compute y[i] = alpha * sumA + beta * sumB */
    vmulsd  %xmm10, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    lea     (%r14,%r8,8), %rax
    vmovsd  %xmm0, (%rax)

    /* Next i */
    inc     %r8
    jmp     .Louter_loop

.Ldone:
    /* Clean up AVX state */
    vzeroupper

    /* Restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits
