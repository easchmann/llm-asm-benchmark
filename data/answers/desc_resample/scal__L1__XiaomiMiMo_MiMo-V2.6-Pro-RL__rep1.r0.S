/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:
 *   edi/rdi = n
 *   xmm0    = a
 *   rdx     = x
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 */

        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        # Broadcast the scalar 'a' into all four lanes of ymm2.
        vbroadcastsd   %xmm0, %ymm2          # ymm2 = (a, a, a, a)

        mov            %rdi, %rcx            # rcx = n
        shr            $3, %rcx               # number of 8-element blocks
        jz             .Lrest

        .p2align 4
.Lloop8:
        vmovupd        (%rdx),      %ymm0     # load x[i .. i+3]
        vmovupd        32(%rdx),    %ymm1     # load x[i+4 .. i+7]
        vmulpd         %ymm2, %ymm0, %ymm0    # scale
        vmulpd         %ymm2, %ymm1, %ymm1
        vmovupd        %ymm0, (%rdx)          # store
        vmovupd        %ymm1, 32(%rdx)
        add            $64, %rdx
        dec            %rcx
        jnz            .Lloop8

.Lrest:
        mov            %rdi, %rcx
        and            $7, %rcx               # remaining elements: 0..7
        jz             .Ldone

        # 4-element remainder (beat of 4 doubles)
        test           $4, %rcx
        jz             1f
        vmovupd        (%rdx),      %ymm0
        vmulpd         %ymm2, %ymm0, %ymm0
        vmovupd        %ymm0, (%rdx)
        add            $32, %rdx
1:
        # 2-element remainder (beat of 2 doubles)
        test           $2, %rcx
        jz             2f
        vmovupd        (%rdx),      %xmm0
        vmulpd         %xmm2, %xmm0, %xmm0    # xmm2[63:0], xmm2[127:64] = a, a
        vmovupd        %xmm0, (%rdx)
        add            $16, %rdx
2:
        # 1-element remainder
        test           $1, %rcx
        jz             3f
        vmovsd         (%rdx),      %xmm0
        vmulsd         %xmm2, %xmm0, %xmm0    # xmm2[63:0] = a
        vmovsd         %xmm0, (%rdx)
3:
.Ldone:
        vzeroupper                             # avoid AVX->SSE transition penalties
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
