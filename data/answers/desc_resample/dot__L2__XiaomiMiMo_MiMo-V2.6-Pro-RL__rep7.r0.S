/*
 *  double dot(long n, const double *x, const double *y);
 *
 *  System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *
 *  The implementation uses 4-wide AVX2 (vmovupd/vmulpd/vaddpd with four
 *  independent accumulators) when the CPU and the OS support the required
 *  state (CPUID + XGETBV check).  Otherwise it falls back to a purely SSE2
 *  (2-wide) implementation.  Both paths finish with a shared scalar loop
 *  for the elements left over at the end of the vectors.
 *
 *  No external function is called.  GNU assembler, AT&T syntax.
 */

    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    pushq   %rbx                  /* %rbx is callee-saved; cpuid clobbers it */
    movq    %rdx, %r8             /* keep y across cpuid                     */

    /*------------------- feature detection -------------------*/
    movl    $1, %eax
    cpuid
    testl   $0x08000000, %ecx     /* CPUID.1:ECX[27]  OSXSAVE */
    jz      .Lno_avx
    testl   $0x10000000, %ecx     /* CPUID.1:ECX[28]  AVX     */
    jz      .Lno_avx
    xorl    %ecx, %ecx
    xgetbv                       /* XCR0 in %edx:%eax        */
    andl    $6, %eax              /* XMM (bit 1) + YMM (bit 2) */
    cmpl    $6, %eax
    jne     .Lno_avx
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $0x20, %ebx           /* CPUID.7.0:EBX[5]  AVX2   */
    jz      .Lno_avx

    movq    %r8, %rdx
    jmp     .Lavx2

.Lno_avx:
    movq    %r8, %rdx
    /* fall through into the SSE2 path */

    /*==================== SSE2 implementation ====================*/
    .p2align 4
.Lsse2:
    xorpd   %xmm0, %xmm0          /* acc 0 */
    xorpd   %xmm1, %xmm1          /* acc 1 */
    xorpd   %xmm2, %xmm2          /* acc 2 */
    xorpd   %xmm3, %xmm3          /* acc 3 */

    cmpq    $8, %rdi
    jb      .Lsse2_2
    movq    %rdi, %rcx
    shrq    $3, %rcx              /* n / 8 blocks */

    .p2align 4
.Lsse2_loop8:
    movupd  (%rsi), %xmm4
    movupd  (%rdx), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm0
    movupd  16(%rsi), %xmm4
    movupd  16(%rdx), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1
    movupd  32(%rsi), %xmm4
    movupd  32(%rdx), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm2
    movupd  48(%rsi), %xmm4
    movupd  48(%rdx), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm3
    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jnz     .Lsse2_loop8
    andq    $7, %rdi              /* remaining elements */

.Lsse2_2:
    cmpq    $2, %rdi
    jb      .Lsse2_reduce
    .p2align 4
.Lsse2_loop2:
    movupd  (%rsi), %xmm4
    movupd  (%rdx), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm0
    addq    $16, %rsi
    addq    $16, %rdx
    subq    $2, %rdi
    cmpq    $2, %rdi
    jae     .Lsse2_loop2

.Lsse2_reduce:
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0          /* [h0, h1] */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1         /* [h1, h1] */
    addsd   %xmm1, %xmm0          /* scalar sum in %xmm0 */
    jmp     .Ltail

    /*==================== AVX2 implementation ====================*/
    .p2align 4
.Lavx2:
    vpxor   %ymm0, %ymm0, %ymm0   /* acc 0 */
    vpxor   %ymm1, %ymm1, %ymm1   /* acc 1 */
    vpxor   %ymm2, %ymm2, %ymm2   /* acc 2 */
    vpxor   %ymm3, %ymm3, %ymm3   /* acc 3 */

    cmpq    $16, %rdi
    jb      .Lavx2_4
    movq    %rdi, %rcx
    shrq    $4, %rcx              /* n / 16 blocks */

    .p2align 4
.Lavx2_loop16:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm6
    vmovupd 32(%rdx), %ymm7
    vmulpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovupd 64(%rsi), %ymm8
    vmovupd 64(%rdx), %ymm9
    vmulpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmovupd 96(%rsi), %ymm10
    vmovupd 96(%rdx), %ymm11
    vmulpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jnz     .Lavx2_loop16
    andq    $15, %rdi             /* remaining elements */

.Lavx2_4:
    cmpq    $4, %rdi
    jb      .Lavx2_reduce
    .p2align 4
.Lavx2_loop4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lavx2_loop4

.Lavx2_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0   /* four partial sums */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   /* [h0, h1]          */
    vunpckhpd %xmm0, %xmm0, %xmm1 /* [h1, h1]          */
    vaddsd  %xmm1, %xmm0, %xmm0   /* scalar sum        */
    vzeroupper
    jmp     .Ltail

    /*============== shared scalar tail / epilogue ==============*/
    .p2align 4
.Ltail:
    testq   %rdi, %rdi
    jz      .Lret
.Ltail_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Lret:
    popq    %rbx
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
