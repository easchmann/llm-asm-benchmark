/* =====================================================================
   double dot(long n, const double *x, const double *y)

   x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
   Uses AVX (256-bit packed double) for the bulk and VEX-encoded scalar
   SSE precision ops for the tail.  No AVX-512, no FMA, no calls.

   Registers:
     rdi = n on entry
     rsi = advancing pointer into x
     rdx = advancing pointer into y
     rax = number of 16-double blocks  (n >> 4)
     rcx = number of 4-double vectors  (n >> 2), later (n>>2)&3
     r8  = scalar tail count           (n & 3)
     ymm0..ymm3 = four vector accumulators
     ymm4..ymm11 = load / multiply temporaries (all caller-saved)
     xmm0 = scalar result

   Element decomposition: 16*(n>>4) + 4*((n>>2)&3) + (n&3) == n for every n.
   ===================================================================== */

        .text
        .globl  dot
        .type   dot, @function
dot:
        /* ---- compute the three phase counters ------------------------ */
        movq    %rdi, %r8
        andq    $3, %r8                 /* r8  = n & 3        : tail      */
        movq    %rdi, %rcx
        shrq    $2, %rcx                /* rcx = n >> 2       : vectors   */
        testq   %rcx, %rcx
        jz      .Lno_vectors            /* n = 1,2,3 : pure scalar path   */

        /* ---- zero the four vector accumulators ----------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rcx, %rax
        shrq    $2, %rax                /* rax = n >> 4       : blocks    */
        andq    $3, %rcx                /* rcx = (n>>2) & 3   : leftover  */

        testq   %rax, %rax
        jz      .Lblocks_done

        /* ---- phase A: 16 doubles per iteration, 4 accumulators ------- */
        .p2align 4
.Lblock_loop:
        vmovupd   0(%rsi), %ymm4
        vmovupd  32(%rsi), %ymm5
        vmovupd  64(%rsi), %ymm6
        vmovupd  96(%rsi), %ymm7
        vmovupd   0(%rdx), %ymm8
        vmovupd  32(%rdx), %ymm9
        vmovupd  64(%rdx), %ymm10
        vmovupd  96(%rdx), %ymm11

        vmulpd    %ymm8,  %ymm4, %ymm4
        vmulpd    %ymm9,  %ymm5, %ymm5
        vmulpd   %ymm10,  %ymm6, %ymm6
        vmulpd   %ymm11,  %ymm7, %ymm7

        vaddpd    %ymm4,  %ymm0, %ymm0
        vaddpd    %ymm5,  %ymm1, %ymm1
        vaddpd    %ymm6,  %ymm2, %ymm2
        vaddpd    %ymm7,  %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rax
        jnz     .Lblock_loop

.Lblocks_done:
        /* ---- phase B: leftover 4-double vectors ---------------------- */
        testq   %rcx, %rcx
        jz      .Lvec_done

        .p2align 4
.Lvec_loop:
        vmovupd   (%rsi), %ymm4
        vmovupd   (%rdx), %ymm5
        vmulpd    %ymm5,  %ymm4, %ymm4
        vaddpd    %ymm4,  %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lvec_loop

.Lvec_done:
        /* ---- reduce ymm0..ymm3 into the low double of xmm0 ----------- */
        vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 = ymm0 + ymm1           */
        vaddpd  %ymm3, %ymm2, %ymm2     /* ymm2 = ymm2 + ymm3           */
        vaddpd  %ymm2, %ymm0, %ymm0     /* all four lanes combined      */
        vextractf128 $1, %ymm0, %xmm1   /* high 128 next to low 128     */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [a0+a2, a1+a3]               */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1[0] = high double        */
        vaddsd  %xmm1, %xmm0, %xmm0     /* full vector sum -> low 64    */
        jmp     .Ltail

        /* ---- no vector work at all (n = 1, 2, 3): total = 0.0 -------- */
.Lno_vectors:
        vxorpd  %xmm0, %xmm0, %xmm0

        /* ---- phase C: scalar tail, 0..3 elements (or n when n < 4) -- */
.Ltail:
        testq   %r8, %r8
        jz      .Ldone

        .p2align 4
.Ltail_loop:
        vmovsd   (%rsi), %xmm1
        vmovsd   (%rdx), %xmm2
        vmulsd   %xmm2,  %xmm1, %xmm1
        vaddsd   %xmm1,  %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Ltail_loop

.Ldone:
        vzeroupper                     /* clean upper half of the ymm regs */
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
