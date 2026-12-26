/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  y -> %rdx,  result -> %xmm0
 *
 * Vectorized dot product using AVX (256-bit) with a 8-element main loop,
 * followed by 4/2/1 element tail handling and a horizontal reduction.
 * No calls to other functions; no AVX-512 instructions.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        # zero the two 256-bit accumulators
        vxorpd  %ymm0, %ymm0, %ymm0            # acc0
        vxorpd  %ymm1, %ymm1, %ymm1            # acc1

        movq    %rdi, %rcx                      # rcx = remaining count
        cmpq    $8, %rcx
        jb      .Lrest                          # small n: go straight to tail

        movq    %rcx, %r8
        shrq    $3, %r8                         # number of 8-element chunks

        .p2align 4
.Lloop8:
        vmovupd (%rsi),        %ymm2            # x[i .. i+3]
        vmovupd 32(%rsi),      %ymm3            # x[i+4 .. i+7]
        vmovupd (%rdx),        %ymm4            # y[i .. i+3]
        vmovupd 32(%rdx),      %ymm5            # y[i+4 .. i+7]
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %r8
        jnz     .Lloop8

.Lrest:
        andq    $7, %rcx                        # elements left (0..7)
        vaddpd  %ymm1, %ymm0, %ymm0             # merge accumulators

        # --- 4 remaining elements ---
        testq   $4, %rcx
        jz      .Lno4
        vmovupd (%rsi),   %ymm2
        vmovupd (%rdx),   %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
.Lno4:
        # --- 2 remaining elements ---
        testq   $2, %rcx
        jz      .Lno2
        vmovupd (%rsi),   %xmm2
        vmovupd (%rdx),   %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        addq    $16, %rsi
        addq    $16, %rdx
.Lno2:
        # --- 1 remaining element ---
        testq   $1, %rcx
        jz      .Lno1
        vmovsd  (%rsi),   %xmm2
        vmovsd  (%rdx),   %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
.Lno1:
        # --- horizontal reduction of ymm0 -> xmm0[0] ---
        vextractf128 $1, %ymm0, %xmm1           # xmm1 = [acc2, acc3]
        vaddpd  %xmm1, %xmm0, %xmm0             # xmm0 = [a0+a2, a1+a3]
        vpermilpd $1, %xmm0, %xmm1              # xmm1 = [a1+a3, a0+a2]
        vaddsd  %xmm1, %xmm0, %xmm0             # xmm0[0] = total sum

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
