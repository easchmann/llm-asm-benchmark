/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 * AVX2; vmovupd/vmovsd everywhere (no alignment assumptions). No calls.
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    push    %rbx
    push    %r12

    mov     %rsi, %rbx
    and     $-4, %rbx              # rbx = n4: n rounded down to multiple of 4
    mov     %rsi, %r10
    and     $-8, %r10              # r10 = n8: n rounded down to multiple of 8

    /* ---- y[0..n) = 0.0 ---- */
    xor     %eax, %eax             # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero8:
    cmp     %r10, %rax
    jge     .Lzero4
    vmovupd %ymm0, (%r8,%rax,8)
    vmovupd %ymm0, 32(%r8,%rax,8)
    add     $8, %rax
    jmp     .Lzero8
.Lzero4:
    cmp     %rbx, %rax             # at most one 4-wide block remains
    jge     .Lzero1
    vmovupd %ymm0, (%r8,%rax,8)
    add     $4, %rax
.Lzero1:                           # 0..3 scalar elements remain
    cmp     %rsi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero1
.Lzero_done:

    /* ---- outer loop over i ---- */
    xor     %r11d, %r11d           # i = 0
    mov     %rdx, %r12             # r12 = &A[i*n] (row pointer)
.Lrow:
    cmp     %rdi, %r11
    jge     .Ldone

    /* ---- tmp[i] = dot(A[i*n..], x[0..n)) ---- */
    xor     %eax, %eax             # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # vector accumulator (elements 0-3 of each 8)
    vxorpd  %ymm1, %ymm1, %ymm1    # vector accumulator (elements 4-7 of each 8)
    vxorpd  %xmm4, %xmm4, %xmm4    # scalar accumulator (lane 0).
                                   # Must NOT be xmm0: a VEX.128 write to xmm0
                                   # zeroes bits 128-255 of ymm0, wiping lanes 2-3.
.Ldot8:
    cmp     %r10, %rax
    jge     .Ldot4
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r12,%rax,8), %ymm3
    vmulpd  32(%rcx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %rax
    jmp     .Ldot8
.Ldot4:
    cmp     %rbx, %rax             # at most one 4-wide block remains
    jge     .Ldot1
    vmovupd (%r12,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
.Ldot1:                            # 0..3 scalar elements remain
    cmp     %rsi, %rax
    jge     .Lhsum
    vmovsd  (%r12,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    inc     %rax
    jmp     .Ldot1
.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0    # merge the two vector accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = vector sum
    vaddsd  %xmm4, %xmm0, %xmm0    # + scalar tail (only lane 0 matters now)
    vmovsd  %xmm0, (%r9,%r11,8)    # tmp[i] = t
    vbroadcastsd %xmm0, %ymm3      # ymm3 = t in all four lanes

    /* ---- y[j] += A[i*n+j] * t for all j ---- */
    xor     %eax, %eax             # j = 0
.Lupd8:
    cmp     %r10, %rax
    jge     .Lupd4
    vmovupd (%r12,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    vmovupd 32(%r12,%rax,8), %ymm2
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  32(%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, 32(%r8,%rax,8)
    add     $8, %rax
    jmp     .Lupd8
.Lupd4:
    cmp     %rbx, %rax             # at most one 4-wide block remains
    jge     .Lupd1
    vmovupd (%r12,%rax,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    add     $4, %rax
.Lupd1:                            # 0..3 scalar elements remain
    cmp     %rsi, %rax
    jge     .Lnext
    vmovsd  (%r12,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    inc     %rax
    jmp     .Lupd1
.Lnext:
    lea     (%r12,%rsi,8), %r12    # advance row pointer by n doubles
    inc     %r11
    jmp     .Lrow

.Ldone:
    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size   atax, .-atax
    .section .note.GNU-stack,"",@progbits
