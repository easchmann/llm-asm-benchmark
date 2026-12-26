/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *
 * Dot product  sum_i x[i]*y[i].
 *  - 256-bit AVX fast path (4 independent accumulators, 16 doubles/iteration)
 *    selected at runtime via CPUID (AVX + OSXSAVE) and XGETBV (YMM state
 *    enabled by the OS).  AVX2 is allowed but not needed (128/256-bit FP
 *    ops are already AVX1).
 *  - portable SSE2 fallback (guaranteed present on x86-64).
 *  - scalar tail for the final n%4 (AVX) / n%2 (SSE) elements: also makes
 *    small n reachable without any out-of-bounds/over-read.
 *  - No AVX-512, no calls, no memory writes except the rbx spill.
 */
    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    push    %rbx                    /* cpuid clobbers ebx (callee-saved)  */
    mov     %rdx, %r8               /* save y: cpuid clobbers edx         */

    /* ---- runtime feature check: AVX + OSXSAVE + OS enabling YMM ---- */
    mov     $1, %eax
    cpuid
    and     $0x18000000, %ecx       /* bit28: AVX, bit27: OSXSAVE         */
    cmp     $0x18000000, %ecx
    jne     .Lsse_path
    xor     %ecx, %ecx              /* XCR0                               */
    xgetbv                          /* EDX:EAX = XCR0 (0F 01 D0)          */
    and     $0x6, %eax              /* bit1: XMM state, bit2: YMM state   */
    cmp     $0x6, %eax
    jne     .Lsse_path

    /* ================= AVX path ================= */
    mov     %r8, %rdx
    vxorps  %ymm0, %ymm0, %ymm0     /* accumulators                       */
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

    mov     %rdi, %rcx
    and     $-16, %rcx              /* doubles to process in 16-wide bulk */
    jz      .Lavx_rem
.Lavx_loop16:
    vmovupd 0(%rsi), %ymm4
    vmulpd  0(%rdx), %ymm4, %ymm4   /* x[i..i+3] * y[i..i+3]              */
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm5
    vmulpd  32(%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%rsi), %ymm6
    vmulpd  64(%rdx), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 96(%rsi), %ymm7
    vmulpd  96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    add     $128, %rsi
    add     $128, %rdx
    sub     $16, %rcx
    jne     .Lavx_loop16

.Lavx_rem:
    mov     %rdi, %rcx
    and     $15, %rcx
    and     $-4, %rcx               /* remaining multiples of 4 doubles   */
    jz      .Lavx_reduce
.Lavx_loop4:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    jne     .Lavx_loop4

.Lavx_reduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0     /* 4 lanes -> low 128 bits            */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* combine both 128-bit lanes         */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add: total in xmm0      */
    vzeroupper
    mov     %rdi, %rcx
    and     $3, %rcx                /* scalar tail: n & 3 elements        */
    jmp     .Lscalar

    /* ================= SSE2 fallback ================= */
.Lsse_path:
    mov     %r8, %rdx
    xorps   %xmm0, %xmm0
    mov     %rdi, %rcx
    and     $-2, %rcx               /* doubles to process in 2-wide pairs */
    jz      .Lsse_tail
.Lsse_loop:
    movupd  (%rsi), %xmm4
    movupd  (%rdx), %xmm5
    mulpd   %xmm5, %xmm4            /* x[i..i+1] * y[i..i+1]              */
    addpd   %xmm4, %xmm0
    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rcx
    jne     .Lsse_loop

.Lsse_tail:
    mov     %rdi, %rcx
    and     $1, %rcx                /* scalar tail: n & 1 elements        */

    /* ================= shared scalar tail ================= */
.Lscalar:
    test    %rcx, %rcx
    jz      .Ldone
.Lscalar_loop:
    movsd   (%rsi), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rcx
    jne     .Lscalar_loop
.Ldone:
    pop     %rbx
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
