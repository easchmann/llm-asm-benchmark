/* atax: y = A^T * (A * x)
 *
 * Arguments (System V AMD64):
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Strategy:
 *   1. Zero y.
 *   2. For each row i: compute tmp[i] = dot(A[i,:], x), then accumulate
 *      y[j] += A[i,j] * tmp[i] for all j (rank-1 update).  Both inner
 *      loops are vectorized 4 doubles at a time with AVX (256-bit),
 *      with scalar epilogues for the n % 4 remainder.
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    push    %rbx
    push    %r12

    mov     %rsi, %r12
    and     $-4, %r12               # n4 = n rounded down to multiple of 4

    /* ---- zero y[0..n-1] ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax              # j = 0
.Lzy_vec:
    cmp     %r12, %rax
    jae     .Lzy_tail
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lzy_vec
.Lzy_tail:
    cmp     %rsi, %rax
    jae     .Lzy_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzy_tail
.Lzy_done:

    /* ---- main loop over rows ---- */
    xor     %ebx, %ebx              # i = 0
    mov     %rdx, %r11              # r11 = &A[i*n], starts at A
.Lrow_loop:
    cmp     %rdi, %rbx
    jae     .Lall_done

    /* tmp[i] = dot(A[i,:], x) */
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator (4 lanes)
    xor     %r10d, %r10d            # j = 0
.Ldot_vec:
    cmp     %r12, %r10
    jae     .Ldot_hsum
    vmovupd (%r11,%r10,8), %ymm2
    vmulpd  (%rcx,%r10,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %r10
    jmp     .Ldot_vec
.Ldot_hsum:
    vextractf128 $1, %ymm1, %xmm2   # fold 4 lanes into 1 scalar
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     # low double of xmm1 = partial sum
.Ldot_tail:
    cmp     %rsi, %r10
    jae     .Ldot_store
    vmovsd  (%r11,%r10,8), %xmm2
    vmulsd  (%rcx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    inc     %r10
    jmp     .Ldot_tail
.Ldot_store:
    vmovsd  %xmm1, (%r9,%rbx,8)     # tmp[i] = dot result

    /* y[j] += A[i,j] * tmp[i] for all j */
    vbroadcastsd (%r9,%rbx,8), %ymm3
    xor     %r10d, %r10d            # j = 0
.Lupd_vec:
    cmp     %r12, %r10
    jae     .Lupd_tail
    vmovupd (%r11,%r10,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  (%r8,%r10,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%r10,8)
    add     $4, %r10
    jmp     .Lupd_vec
.Lupd_tail:
    cmp     %rsi, %r10
    jae     .Lrow_next
    vmovsd  (%r11,%r10,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2     # xmm3 low lane holds tmp[i]
    vaddsd  (%r8,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%r10,8)
    inc     %r10
    jmp     .Lupd_tail
.Lrow_next:
    lea     (%r11,%rsi,8), %r11     # advance row pointer by n doubles
    inc     %rbx
    jmp     .Lrow_loop

.Lall_done:
    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
