        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0 (lane 0) */

        vxorpd  %ymm0, %ymm0, %ymm0          /* accumulator A (4 lanes)  */
        vxorpd  %ymm1, %ymm1, %ymm1          /* accumulator B (4 lanes)  */
        vxorpd  %ymm6, %ymm6, %ymm6          /* tail accumulator (2 lanes) */

        cmp     $8, %rdi
        jl      .Ldot_rest

        /* ---- 8-wide unrolled loop -------------------------------- */
.Ldot_loop8:
        vmovupd (%rsi), %ymm2                /* x[k .. k+3]              */
        vmovupd (%rdx), %ymm3                /* y[k .. k+3]              */
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4              /* x[k+4 .. k+7]            */
        vmovupd 32(%rdx), %ymm5              /* y[k+4 .. k+7]            */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        add     $64, %rsi
        add     $64, %rdx
        sub     $8, %rdi
        cmp     $8, %rdi
        jge     .Ldot_loop8

.Ldot_rest:
        /* ---- 4-wide tail (at most once) --------------------------- */
        cmp     $4, %rdi
        jl      .Ldot_tail2

        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi

.Ldot_tail2:
        /* ---- 2-wide tail (at most once), 2 lanes into %xmm6 ------- */
        cmp     $2, %rdi
        jl      .Ldot_tail1

        vmovupd (%rsi), %xmm2                /* x[i], x[i+1]            */
        vmovupd (%rdx), %xmm3                /* y[i], y[i+1]            */
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm6, %xmm6          /* both lanes live!        */
        add     $16, %rsi
        add     $16, %rdx
        sub     $2, %rdi

.Ldot_tail1:
        /* ---- 1-wide tail (at most once) --------------------------- */
        cmp     $1, %rdi
        jne     .Ldot_reduce

        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6          /* lane 0 of %xmm6         */

.Ldot_reduce:
        /* merge the two 4-lane accumulators                          */
        vaddpd          %ymm1, %ymm0, %ymm0           /* ymm0 = A + B */
        vextractf128    $1, %ymm0, %xmm3
        vaddpd          %xmm3, %xmm0, %xmm0           /* [s0+s2, s1+s3] */
        vunpckhpd       %xmm0, %xmm0, %xmm3           /* [s1+s3, s1+s3] */
        vaddpd          %xmm3, %xmm0, %xmm0           /* lane0 = s0..s3 */

        /* merge both lanes of the tail accumulator (fix)             */
        vunpckhpd       %xmm6, %xmm6, %xmm3           /* lane0 = tail lane1 */
        vaddsd          %xmm3, %xmm6, %xmm6           /* lane0 = t0 + t1    */
        vaddsd          %xmm6, %xmm0, %xmm0

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
