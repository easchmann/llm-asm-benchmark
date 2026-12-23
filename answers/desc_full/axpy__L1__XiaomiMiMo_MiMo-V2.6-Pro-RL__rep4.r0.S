        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        # System V ABI:  n -> %rdi   a -> %xmm0   x -> %rsi   y -> %rdx
        # y[i] <- a * x[i] + y[i],  i = 0 .. n-1
        # %xmm0 is never overwritten; %ymm3 holds the broadcast of a.

        vbroadcastsd    %xmm0, %ymm3        # ymm3 = [a, a, a, a]

        # ---- vector loop: 8 doubles (2 x 256 bit) per iteration ----
        movq    %rdi, %rcx
        shrq    $3, %rcx                    # rcx = n / 8
        je      .Lrest

        .p2align 4
.Lloop8:
        vmovupd (%rsi),      %ymm1
        vmovupd (%rdx),      %ymm2
        vmovupd 32(%rsi),    %ymm4
        vmovupd 32(%rdx),    %ymm5

        vmulpd  %ymm3, %ymm1, %ymm1         # a * x[i]
        vmulpd  %ymm3, %ymm4, %ymm4         # a * x[i+4]
        vaddpd  %ymm2, %ymm1, %ymm1         # + y[i]
        vaddpd  %ymm5, %ymm4, %ymm4         # + y[i+4]

        vmovupd %ymm1, (%rdx)
        vmovupd %ymm4, 32(%rdx)

        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jne     .Lloop8

        # ---- remaining elements: n & 7 of them ----
.Lrest:
        movq    %rdi, %rcx
        andq    $7, %rcx                    # 0 .. 7 elements left
        je      .Ldone

        cmpq    $4, %rcx
        jb      .Lscalar

        # one 4-wide vector chunk
        vmovupd (%rsi), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        andl    $3, %ecx                    # 0 .. 3 elements left (rcx <= 7 here)
        je      .Ldone

        # ---- scalar tail: 1 .. 3 elements ----
.Lscalar:
        movsd   (%rsi), %xmm1
        mulsd   %xmm0, %xmm1                # a * x[i]
        addsd   (%rdx), %xmm1               # + y[i]
        movsd   %xmm1, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
