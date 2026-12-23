# void scal(long n, double a, double *x)
# x[i] <- a * x[i] for i in 0..n-1
# GNU assembler, AT&T syntax, x86-64 System V, AVX/AVX2 (no AVX-512)

        .text
        .globl  scal
        .type   scal, @function

scal:
        # n   arrives in RDI
        # a   arrives in XMM0 (low 64 bits)
        # x   arrives in RSI
        movq    %rdi, %rdx              # RDX = remaining element count (n)
        movq    %rsi, %rdi              # RDI = running pointer into x
        vbroadcastsd %xmm0, %ymm0       # YMM0 = {a,a,a,a}; XMM0's low lane still holds a

        # ---- vector loop: process 4 doubles per iteration ----
        cmpq    $4, %rdx
        jl      .Ltail
.Lvec_loop:
        vmulpd  (%rdi), %ymm0, %ymm1    # YMM1 = a * x[i..i+3]
        vmovupd %ymm1, (%rdi)           # store back (unaligned allowed)
        addq    $32, %rdi               # advance 4 doubles
        subq    $4, %rdx
        cmpq    $4, %rdx
        jge     .Lvec_loop

        # ---- scalar tail: process remaining n mod 4 doubles ----
.Ltail:
        testq   %rdx, %rdx
        je      .Ldone
.Ltail_loop:
        vmulsd  (%rdi), %xmm0, %xmm1    # XMM1 = a * x[i]
        vmovsd  %xmm1, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .size   scal, .-scal
