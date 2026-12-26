    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    /* rdi = n (>= 1), rsi = x, result returned in xmm0 */

    vpxor       %ymm0, %ymm0, %ymm0        /* accumulator = 0                    */

    movq        %rdi, %rax                 /* rax = n & ~3 = vector loop bound   */
    andq        $-4, %rax
    xorl        %ecx, %ecx                 /* i = 0                              */
    testq       %rax, %rax
    jz          .Lnrm2_scalar              /* n < 4: no full 4-element block     */

    .p2align 4
.Lnrm2_vec:
    vmovups     (%rsi,%rcx,8), %ymm1       /* x[i .. i+3], unaligned             */
    vmulpd      %ymm1, %ymm1, %ymm1        /* squares                            */
    vaddpd      %ymm1, %ymm0, %ymm0        /* accumulate                         */
    addq        $4, %rcx
    cmpq        %rax, %rcx
    jb          .Lnrm2_vec

    /* reduce 4 lanes -> 1 lane in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vmovhlps    %xmm0, %xmm0, %xmm1        /* xmm1 low = xmm0 high 64-bit lane   */
    vaddsd      %xmm1, %xmm0, %xmm0

.Lnrm2_scalar:
    cmpq        %rdi, %rcx
    jge         .Lnrm2_finish

    .p2align 4
.Lnrm2_sloop:
    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $1, %rcx
    cmpq        %rdi, %rcx
    jl          .Lnrm2_sloop

.Lnrm2_finish:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
