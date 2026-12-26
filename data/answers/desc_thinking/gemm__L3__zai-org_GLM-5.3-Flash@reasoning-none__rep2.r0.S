/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 *   C := alpha * A * B + beta * C
 *
 * A: ni x nk, B: nk x nj, C: ni x nj, all row-major, non-overlapping.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * AVX / AVX2 only (no AVX-512), calls no other function.
 *
 * Arguments:
 *   ni -> rdi   nj -> rsi   nk -> rdx   alpha -> xmm0   beta -> xmm1
 *   C  -> rcx   A  -> r8    B  -> r9
 */
        .text
        .globl gemm
        .type  gemm, @function
        .p2align 4
gemm:
        push   %rbp
        push   %rbx
        push   %r12
        push   %r13
        push   %r14
        push   %r15
        sub    $32, %rsp                 /* scratch area */

        /* ymm15 = {alpha,...}, ymm14 = {beta,...} */
        vmovsd       %xmm0, (%rsp)
        vbroadcastsd (%rsp), %ymm15
        vmovsd       %xmm1, (%rsp)
        vbroadcastsd (%rsp), %ymm14

        /* Control masks for the final partial block.  r = nj & 15 is the
           number of columns in that block.  Group g (columns 4g..4g+3 of
           the block) is controlled by ymm(13-g): lane l is live iff
           4g + l < r, i.e. (r - 4g) > l (signed 64-bit compare), so a
           non-positive r-4g gives an all-zero (never touching) mask.   */
        movq   $0,  (%rsp)
        movq   $1,  8(%rsp)
        movq   $2,  16(%rsp)
        movq   $3,  24(%rsp)
        vmovdqu (%rsp), %ymm9             /* lane indices 0..3 */
        mov    %rsi, %rax
        and    $15, %rax
        vmovq  %rax, %xmm8
        vpbroadcastq %xmm8, %ymm8
        vpcmpgtq %ymm9, %ymm8, %ymm13     /* group 0 */
        sub    $4, %rax
        vmovq  %rax, %xmm8
        vpbroadcastq %xmm8, %ymm8
        vpcmpgtq %ymm9, %ymm8, %ymm12     /* group 1 */
        sub    $4, %rax
        vmovq  %rax, %xmm8
        vpbroadcastq %xmm8, %ymm8
        vpcmpgtq %ymm9, %ymm8, %ymm11     /* group 2 */
        sub    $4, %rax
        vmovq  %rax, %xmm8
        vpbroadcastq %xmm8, %ymm8
        vpcmpgtq %ymm9, %ymm8, %ymm10     /* group 3 */

        /* Persistent state:
             r15 = rows left     r14 = nk        rsi = nj    r9 = B
             r12 = A row base    r13 = running C pointer
             rbx = columns left  rbp = B chunk base
             r10 = A walker      r11 = B walker  rdx = k counter
             ymm0-3 accumulators ymm4 broadcast  ymm5 temp
             ymm10-13 masks      ymm14 beta      ymm15 alpha    */
        mov    %rdi, %r15
        mov    %rdx, %r14
        mov    %r8,  %r12
        mov    %rcx, %r13

.Lrow:                                  /* ---- one row of C ---- */
        mov    %rsi, %rbx
        mov    %r9,  %rbp
        .p2align 4
.Lblk16:                                /* full 16-column chunks */
        cmp    $16, %rbx
        jl     .Ltail
        vxorpd %ymm0, %ymm0, %ymm0
        vxorpd %ymm1, %ymm1, %ymm1
        vxorpd %ymm2, %ymm2, %ymm2
        vxorpd %ymm3, %ymm3, %ymm3
        mov    %r14, %rdx
        mov    %r12, %r10
        mov    %rbp, %r11
        .p2align 4
.Lk16:
        vbroadcastsd (%r10), %ymm4      /* a_ik */
        vmovupd    (%r11), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%r11), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        add    $8, %r10
        lea    (%r11,%rsi,8), %r11      /* next row of B */
        dec    %rdx
        jnz    .Lk16
        vmulpd %ymm15, %ymm0, %ymm0
        vmulpd %ymm15, %ymm1, %ymm1
        vmulpd %ymm15, %ymm2, %ymm2
        vmulpd %ymm15, %ymm3, %ymm3
        vmovupd (%r13), %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r13)
        vmovupd 32(%r13), %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm1, %ymm1
        vmovupd %ymm1, 32(%r13)
        vmovupd 64(%r13), %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm2, %ymm2
        vmovupd %ymm2, 64(%r13)
        vmovupd 96(%r13), %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, 96(%r13)
        add    $128, %r13
        add    $128, %rbp
        sub    $16, %rbx
        jmp    .Lblk16

.Ltail:                                 /* last (nj & 15) columns */
        test   %rbx, %rbx
        jz     .Lrow_end
        vxorpd %ymm0, %ymm0, %ymm0
        vxorpd %ymm1, %ymm1, %ymm1
        vxorpd %ymm2, %ymm2, %ymm2
        vxorpd %ymm3, %ymm3, %ymm3
        mov    %r14, %rdx
        mov    %r12, %r10
        mov    %rbp, %r11
        cmp    $4, %rbx
        jg     .Lkt16                   /* r in 5..15: masked 16 */
        .p2align 4
.Lkt4:                                  /* r in 1..4: masked 4 */
        vbroadcastsd (%r10), %ymm4
        vmaskmovpd (%r11), %ymm13, %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        add    $8, %r10
        lea    (%r11,%rsi,8), %r11
        dec    %rdx
        jnz    .Lkt4
        vmulpd %ymm15, %ymm0, %ymm0
        vmaskmovpd (%r13), %ymm13, %ymm5   /* beta*C */
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm0, %ymm0
        vmaskmovpd %ymm0, %ymm13, (%r13)
        jmp    .Ltail_adv
        .p2align 4
.Lkt16:
        vbroadcastsd (%r10), %ymm4
        vmaskmovpd    (%r11), %ymm13, %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmaskmovpd 32(%r11), %ymm12, %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmaskmovpd 64(%r11), %ymm11, %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmaskmovpd 96(%r11), %ymm10, %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        add    $8, %r10
        lea    (%r11,%rsi,8), %r11
        dec    %rdx
        jnz    .Lkt16
        vmulpd %ymm15, %ymm0, %ymm0
        vmulpd %ymm15, %ymm1, %ymm1
        vmulpd %ymm15, %ymm2, %ymm2
        vmulpd %ymm15, %ymm3, %ymm3
        vmaskmovpd    (%r13), %ymm13, %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm0, %ymm0
        vmaskmovpd %ymm0, %ymm13, (%r13)
        vmaskmovpd 32(%r13), %ymm12, %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm1, %ymm1
        vmaskmovpd %ymm1, %ymm12, 32(%r13)
        vmaskmovpd 64(%r13), %ymm11, %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm2, %ymm2
        vmaskmovpd %ymm2, %ymm11, 64(%r13)
        vmaskmovpd 96(%r13), %ymm10, %ymm5
        vmulpd %ymm14, %ymm5, %ymm5
        vaddpd %ymm5, %ymm3, %ymm3
        vmaskmovpd %ymm3, %ymm10, 96(%r13)

.Ltail_adv:
        lea    (%r13,%rbx,8), %r13      /* advance by (nj & 15)*8 bytes */

.Lrow_end:
        lea    (%r12,%r14,8), %r12      /* next row of A */
        dec    %r15
        jnz    .Lrow

        add    $32, %rsp
        vzeroupper
        pop    %r15
        pop    %r14
        pop    %r13
        pop    %r12
        pop    %rbx
        pop    %rbp
        ret

        .size gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
