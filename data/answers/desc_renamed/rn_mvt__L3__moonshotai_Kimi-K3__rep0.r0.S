/* cross_accumulate:  u += K*b , v += K^T*c
 *
 * K is column-major:  K(i,j) = K[j*n + i].
 * Strategy: one pass over K, column by column (fully sequential stream).
 * For each column j:
 *      u[i] += K[i*n? no: j*n+i] * b[j]     for all i   (vector FMA)
 *      v[j] += sum_i K[j*n+i] * c[i]                    (dot product)
 *
 * Arguments (SysV):
 *   rdi = b, rsi = v, rdx = n, rcx = K, r8 = u, r9 = c
 */
    .text
    .globl  cross_accumulate
    .type   cross_accumulate, @function
cross_accumulate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* byte counts derived from n */
    movq    %rdx, %rbx
    shlq    $3, %rbx              /* rbx = 8*n  (column stride / row bytes)   */
    movq    %rdx, %r12
    andq    $-16, %r12
    shlq    $3, %r12              /* r12 = bytes processed 16 at a time       */
    movq    %rdx, %r13
    andq    $-4, %r13
    shlq    $3, %r13              /* r13 = bytes processed  4 at a time       */

    movq    %rcx, %r11            /* r11 = pointer to current column of K     */
    xorl    %ecx, %ecx            /* j = 0                                    */

.Lcol:
    vbroadcastsd (%rdi,%rcx,8), %ymm15   /* ymm15 = b[j] in all lanes */

    vxorpd  %ymm8,  %ymm8,  %ymm8
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11       /* dot-product accumulators */

    xorl    %eax, %eax              /* rax = i as byte offset */

    /* ---- main loop: 16 doubles per iteration ---- */
.Lblk16:
    cmpq    %r12, %rax
    jae     .Lblk4

    vmovupd   (%r11,%rax), %ymm0         /* K(i..i+15, j) */
    vmovupd 32(%r11,%rax), %ymm1
    vmovupd 64(%r11,%rax), %ymm2
    vmovupd 96(%r11,%rax), %ymm3

    vmovupd   (%r8,%rax), %ymm4          /* u chunk */
    vmovupd 32(%r8,%rax), %ymm5
    vmovupd 64(%r8,%rax), %ymm6
    vmovupd 96(%r8,%rax), %ymm7

    vfmadd231pd %ymm15, %ymm0, %ymm4     /* u += K(:,j)*b[j] */
    vfmadd231pd %ymm15, %ymm1, %ymm5
    vfmadd231pd %ymm15, %ymm2, %ymm6
    vfmadd231pd %ymm15, %ymm3, %ymm7

    vmovupd %ymm4,   (%r8,%rax)
    vmovupd %ymm5, 32(%r8,%rax)
    vmovupd %ymm6, 64(%r8,%rax)
    vmovupd %ymm7, 96(%r8,%rax)

    vmovupd   (%r9,%rax), %ymm4          /* c chunk */
    vmovupd 32(%r9,%rax), %ymm5
    vmovupd 64(%r9,%rax), %ymm6
    vmovupd 96(%r9,%rax), %ymm7

    vfmadd231pd %ymm4, %ymm0, %ymm8      /* acc += K(:,j)*c */
    vfmadd231pd %ymm5, %ymm1, %ymm9
    vfmadd231pd %ymm6, %ymm2, %ymm10
    vfmadd231pd %ymm7, %ymm3, %ymm11

    addq    $128, %rax
    jmp     .Lblk16

    /* ---- 4 doubles per iteration ---- */
.Lblk4:
    cmpq    %r13, %rax
    jae     .Lreduce
    vmovupd (%r11,%rax), %ymm0
    vmovupd (%r8,%rax),  %ymm4
    vfmadd231pd %ymm15, %ymm0, %ymm4
    vmovupd %ymm4, (%r8,%rax)
    vmovupd (%r9,%rax),  %ymm4
    vfmadd231pd %ymm4, %ymm0, %ymm8
    addq    $32, %rax
    jmp     .Lblk4

    /* ---- horizontal sum of accumulators -> xmm8 ---- */
.Lreduce:
    vaddpd  %ymm9,  %ymm8,  %ymm8
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm8,  %ymm8
    vextractf128 $1, %ymm8, %xmm9
    vaddpd  %xmm9, %xmm8, %xmm8
    vunpckhpd %xmm8, %xmm8, %xmm9
    vaddsd  %xmm9, %xmm8, %xmm8

    /* ---- scalar tail (n % 4 elements) ---- */
.Ltail:
    cmpq    %rbx, %rax
    jae     .Ltaildone
    vmovsd  (%r11,%rax), %xmm0           /* K(i,j) */
    vmovsd  (%r8,%rax),  %xmm1
    vfmadd231sd %xmm15, %xmm0, %xmm1     /* u[i] += K(i,j)*b[j] */
    vmovsd  %xmm1, (%r8,%rax)
    vmovsd  (%r9,%rax),  %xmm2
    vfmadd231sd %xmm2, %xmm0, %xmm8      /* acc  += K(i,j)*c[i] */
    addq    $8, %rax
    jmp     .Ltail
.Ltaildone:

    vaddsd  (%rsi,%rcx,8), %xmm8, %xmm0  /* v[j] += K(:,j).c */
    vmovsd  %xmm0, (%rsi,%rcx,8)

    addq    %rbx, %r11                   /* advance to next column of K */
    incq    %rcx
    cmpq    %rdx, %rcx
    jb      .Lcol

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   cross_accumulate, .-cross_accumulate

    .section .note.GNU-stack,"",@progbits
