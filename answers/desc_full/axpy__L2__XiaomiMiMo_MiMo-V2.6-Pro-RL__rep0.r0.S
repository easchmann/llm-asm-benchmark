        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 5

# void axpy(long n, double a, const double *x, double *y);
#   rdi = n, xmm0 = a, rsi = x, rdx = y
axpy:
        vbroadcastsd    %xmm0, %ymm0          # ymm0 = {a, a, a, a}
        movq            %rdi, %rcx            # rcx = remaining elements

        # ---- main loop: 8 doubles (2 x YMM) per iteration ----
        cmpq            $8, %rcx
        jb              .Lrem4
        .p2align 4
.Lloop8:
        vmovupd         (%rsi), %ymm1
        vmovupd         (%rdx), %ymm2
        vmulpd          %ymm0, %ymm1, %ymm1   # a * x[i]
        vaddpd          %ymm2, %ymm1, %ymm1   # a * x[i] + y[i]
        vmovupd         %ymm1, (%rdx)

        vmovupd         32(%rsi), %ymm1
        vmovupd         32(%rdx), %ymm2
        vmulpd          %ymm0, %ymm1, %ymm1
        vaddpd          %ymm2, %ymm1, %ymm1
        vmovupd         %ymm1, 32(%rdx)

        addq            $64, %rsi
        addq            $64, %rdx
        subq            $8, %rcx
        cmpq            $8, %rcx
        jae             .Lloop8

        # ---- block of 4 doubles if at least 4 remain ----
.Lrem4:
        cmpq            $4, %rcx
        jb              .Lrem1
        vmovupd         (%rsi), %ymm1
        vmovupd         (%rdx), %ymm2
        vmulpd          %ymm0, %ymm1, %ymm1
        vaddpd          %ymm2, %ymm1, %ymm1
        vmovupd         %ymm1, (%rdx)
        addq            $32, %rsi
        addq            $32, %rdx
        subq            $4, %rcx

        # ---- scalar tail: 0..3 elements ----
.Lrem1:
        testq           %rcx, %rcx
        jz              .Ldone
.Lloop1:
        vmovsd          (%rsi), %xmm1
        vmulsd          %xmm0, %xmm1, %xmm1   # a * x[i]
        vaddsd          (%rdx), %xmm1, %xmm1  # a * x[i] + y[i]
        vmovsd          %xmm1, (%rdx)
        addq            $8, %rsi
        addq            $8, %rdx
        decq            %rcx
        jnz             .Lloop1

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy
        .section .note.GNU-stack,"",@progbits
