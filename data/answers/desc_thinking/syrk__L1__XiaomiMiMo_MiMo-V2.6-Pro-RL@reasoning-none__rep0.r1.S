// syrk.s
// void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
//
// System V AMD64 ABI:
//   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
//
// C is n x n (row-major), A is n x m (row-major).
// Only the lower triangle of C (j <= i) is updated:
//     C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k]

.text
.globl syrk
.type syrk, @function

syrk:
    // Preserve callee-saved registers we need.
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // Build broadcasted alpha/beta vectors once.
    vbroadcastsd %xmm0, %ymm10          // ymm10 = [alpha]*4
    vbroadcastsd %xmm1, %ymm11          // ymm11 = [beta ]*4

    // Keep scalars for tail handling in xmm8 / xmm9.
    vmovapd %xmm0, %xmm8                // xmm8 = alpha
    vmovapd %xmm1, %xmm9                // xmm9 = beta

    // Move pointers to registers we will use; also n into a fixed
    // scratch that we keep up to date. We use:
    //   rdi = n        (loop bound for i)
    //   rsi = m        (loop bound for k)
    //   rdx = C
    //   rcx = A
    //   r8  = i (row counter)
    xor     %r8, %r8

.Lrow_loop:
    cmp     %rdi, %r8
    jge     .Lend

    // r12 = &A[i][0]
    mov     %r8, %r12
    imul    %rsi, %r12
    lea     (%rcx, %r12, 8), %r12

    // r13 = &C[i][0]
    mov     %r8, %r13
    imul    %rdi, %r13
    lea     (%rdx, %r13, 8), %r13

    // j loop: j = 0 .. i
    xor     %r9, %r9

.Lcol_loop:
    cmp     %r8, %r9
    jg      .Lnext_row

    // r10 = &A[j][0]
    mov     %r9, %r10
    imul    %rsi, %r10
    lea     (%rcx, %r10, 8), %r10

    // ---- dot product: sum_k A[i][k] * A[j][k] ----
    // Vectorized main loop: 4 doubles per iteration.
    vxorpd  %ymm4, %ymm4, %ymm4         // accum0
    vxorpd  %ymm5, %ymm5, %ymm5         // accum1

    mov     %rsi, %r11
    shr     $2, %r11                     // r11 = m >> 2
    jz      .Ldot_vector_done

    mov     %r11, %r14                   // loop counter on vector iters

.Ldotvec:
    vmovupd (%r12), %ymm0
    vmulpd  (%r10), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    add     $32, %r12
    add     $32, %r10
    dec     %r14
    jnz     .Ldotvec

    // Sum the two accumulators and then all 4 lanes.
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm3          // xmm3 = partial dot
    jmp     .Ldot_scalar_start

.Ldot_vector_done:
    // No vector iterations: scalar from scratch.
    vxorpd  %xmm3, %xmm3, %xmm3

.Ldot_scalar_start:
    // Remaining elements: m & 3
    mov     %rsi, %r11
    and     $3, %r11
    jz      .Ldot_done

.Ldotscal:
    vmovsd  (%r12), %xmm0
    vmulsd  (%r10), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    add     $8, %r12
    add     $8, %r10
    dec     %r11
    jnz     .Ldotscal

.Ldot_done:
    // Compute C[i][j] = alpha * dot + beta * C[i][j]
    vmulsd  %xmm8, %xmm3, %xmm3          // alpha * dot
    vmovsd  (%r13, %r9, 8), %xmm4        // C[i][j]
    vmulsd  %xmm9, %xmm4, %xmm4          // beta * C[i][j]
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13, %r9, 8)

    // Reset the row/col pointers that we advanced during the dot product
    // (we moved r12 and r10 forward). Easiest: recompute from r8 / r9.
    mov     %r8, %r12
    imul    %rsi, %r12
    lea     (%rcx, %r12, 8), %r12

    inc     %r9
    jmp     .Lcol_loop

.Lnext_row:
    inc     %r8
    jmp     .Lrow_loop

.Lend:
    // Restore callee-saved registers.
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size syrk, .-syrk

.section .note.GNU-stack,"",@progbits
