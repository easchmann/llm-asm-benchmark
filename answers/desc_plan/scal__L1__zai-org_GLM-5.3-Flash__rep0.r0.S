# void scal(long n, double a, double *x)
# System V AMD64: n in RDI, a in XMM0 (low double), x in RSI
# Computes x[i] = a * x[i] for i = 0 .. n-1, updating x in place.
# Main loop: AVX, 4 doubles per iteration (YMM).
# Tail:      scalar double ops for n mod 4 remaining elements.

        .text
        .globl  scal
        .type   scal, @function
scal:
        # Broadcast a into all four 64-bit lanes of YMM0.
        # The low lane of XMM0 still contains the original scalar,
        # which the tail loop uses via VMULSD.
        vmovddup %xmm0, %ymm0            # YMM0 = [a, a, a, a]

        # Compute tail count: RDX = n mod 4
        movq    %rdi, %rdx
        andq    $3, %rdx

        # Compute vector block count: RCX = floor(n / 4)
        movq    %rdi, %rcx
        shrq    $2, %rcx

        # ---------- main vector loop: 4 doubles per iteration ----------
        testq   %rcx, %rcx
        jz      .Ltail
.Lvec_loop:
        vmovupd (%rsi), %ymm1            # load 4 doubles (unaligned OK)
        vmulpd  %ymm0, %ymm1, %ymm1      # ymm1 = a * x[i..i+3]
        vmovupd %ymm1, (%rsi)            # store back in place
        addq    $32, %rsi                # advance pointer by 4 doubles
        decq    %rcx
        jnz     .Lvec_loop

        # ---------- scalar tail: n mod 4 elements ----------
.Ltail:
        testq   %rdx, %rdx
        jz      .Ldone
.Ltail_loop:
        vmovsd  (%rsi), %xmm1            # load 1 double
        vmulsd  %xmm0, %xmm1, %xmm1      # xmm1 = a * x[i]
        vmovsd  %xmm1, (%rsi)            # store back
        addq    $8, %rsi                 # advance pointer by 1 double
        decq    %rdx
        jnz     .Ltail_loop

.Ldone:
        vzeroupper                       # clear upper YMM halves before ret
        ret
.Lend_scal:
        .size   scal, .Lend_scal - scal
