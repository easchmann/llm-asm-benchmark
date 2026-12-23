        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0 */
        vxorpd  %ymm0, %ymm0, %ymm0          /* accumulator A (4 lanes)  */
        vxorpd  %ymm1, %ymm1, %ymm1          /* accumulator B (4 lanes)  */
        vxorpd  %xmm6, %xmm6, %xmm6          /* scalar/small tail sum    */

        cmp     $8, %rdi
        jl      .Ldot_rest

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
        cmp     $2, %rdi
        jl      .Ldot_tail1

        vmovupd (%rsi), %xmm2                /* 2 doubles                */
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm6, %xmm6
        add     $16, %rsi
        add     $16, %rdx
        sub     $2, %rdi

.Ldot_tail1:
        cmp     $1, %rdi
        jne     .Ldot_reduce

        vmovsd  (%rsi), %xmm2                /* last element             */
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm6, %xmm6

.Ldot_reduce:
        vaddpd          %ymm1, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm3
        vaddpd          %xmm3, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm3
        vaddpd          %xmm3, %xmm0, %xmm0
        vaddsd          %xmm6, %xmm0, %xmm0
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
