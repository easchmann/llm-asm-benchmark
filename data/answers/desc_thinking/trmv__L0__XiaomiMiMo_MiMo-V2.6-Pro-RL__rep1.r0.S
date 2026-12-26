/*
 * trmv: lower-triangular matrix–vector product
 *
 *   void trmv(long n, const double *L, const double *x, double *y);
 *
 *   L is n x n, row-major; only the part j <= i is used.
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * System V AMD64 ABI:  rdi = n, rsi = L, rdx = x, rcx = y
 * Uses only AVX (VEX / 256-bit) plus base integer instructions.
 */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        /* r11 = row stride in bytes (8*n)                            */
        lea     (,%rdi,8), %r11
        /* r8  = running pointer to the beginning of row i            */
        mov     %rsi, %r8
        /* r9  = i                                                    */
        xor     %r9d, %r9d

        .p2align 4
.Lrow:
        lea     1(%r9), %rax            /* rax = m = i+1  (dot length)*/

        /* zero all SIMD accumulators                                  */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4     /* leftover 4-wide groups     */
        vxorpd  %xmm6, %xmm6, %xmm6     /* leftover scalar tail       */

        xor     %esi, %esi              /* byte offset inside row/x   */

        /* ---- main loop: 16 doubles (4 x ymm) per iteration -------- */
        mov     %rax, %r10
        shr     $4, %r10                /* number of 16-wide blocks   */
        je      .Ltail4

        .p2align 4
.Lblk:
        vmovupd       0(%r8,%rsi), %ymm8
        vmovupd       0(%rdx,%rsi), %ymm9
        vmulpd        %ymm9, %ymm8, %ymm8
        vaddpd        %ymm8, %ymm0, %ymm0

        vmovupd      32(%r8,%rsi), %ymm8
        vmovupd      32(%rdx,%rsi), %ymm9
        vmulpd        %ymm9, %ymm8, %ymm8
        vaddpd        %ymm8, %ymm1, %ymm1

        vmovupd      64(%r8,%rsi), %ymm8
        vmovupd      64(%rdx,%rsi), %ymm9
        vmulpd        %ymm9, %ymm8, %ymm8
        vaddpd        %ymm8, %ymm2, %ymm2

        vmovupd      96(%r8,%rsi), %ymm8
        vmovupd      96(%rdx,%rsi), %ymm9
        vmulpd        %ymm9, %ymm8, %ymm8
        vaddpd        %ymm8, %ymm3, %ymm3

        prefetcht1   256(%r8,%rsi)
        prefetcht1   256(%rdx,%rsi)

        add     $128, %rsi
        dec     %r10
        jnz     .Lblk

        /* ---- leftover 4-wide groups ------------------------------- */
.Ltail4:
        mov     %rax, %r10
        and     $15, %r10
        shr     $2, %r10
        je      .Ltail1
.Lt4:
        vmovupd (%r8,%rsi),  %ymm8
        vmovupd (%rdx,%rsi), %ymm9
        vmulpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        add     $32, %rsi
        dec     %r10
        jnz     .Lt4

        /* ---- leftover scalar elements ----------------------------- */
.Ltail1:
        mov     %rax, %r10
        and     $3, %r10
        je      .Lreduce
.Lt1:
        vmovsd  (%r8,%rsi),  %xmm7
        vmulsd  (%rdx,%rsi), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        add     $8, %rsi
        dec     %r10
        jnz     .Lt1

        /* ---- horizontal reduction and store y[i] ------------------ */
.Lreduce:
        vaddpd       %ymm1, %ymm0, %ymm0      /* lane-wise combine     */
        vaddpd       %ymm3, %ymm2, %ymm2
        vaddpd       %ymm2, %ymm0, %ymm0
        vaddpd       %ymm4, %ymm0, %ymm0      /* + tail-4 groups       */
        vextractf128 $1, %ymm0, %xmm1         /* high 128 bits         */
        vaddpd       %xmm1, %xmm0, %xmm0      /* [s0+s2, s1+s3]        */
        vhaddpd      %xmm0, %xmm0, %xmm0      /* lane 0 = total        */
        vaddsd       %xmm6, %xmm0, %xmm0      /* + scalar tail         */
        vmovsd       %xmm0, (%rcx,%r9,8)      /* y[i] = ...            */

        /* ---- next row --------------------------------------------- */
        add     $1, %r9
        add     %r11, %r8                     /* advance row pointer   */
        cmp     %rdi, %r9
        jl      .Lrow

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
