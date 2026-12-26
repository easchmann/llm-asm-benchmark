# gesummv(long n, double alpha, double beta,
#         const double *A, const double *B, double *tmp,
#         const double *x, double *y)
#
#   y = alpha * (A*x) + beta * (B*x)        (tmp is scratch only)
#
# System V AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx, tmp=rcx, x=r8, y=r9
#
# Strategy: one pass over the rows.  For every row both dot products
# (row of A)*x and (row of B)*x are accumulated with AVX (4 doubles per
# ymm register, 4 independent accumulators to break the dependency chain),
# the tail elements (n % 16) are done with scalar SSE instructions.
# Only SSE/AVX are used; no external calls are made.

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        push    %r12

        mov     %r8, %r12               # r12 = x (base, kept for every row)
        mov     %rdi, %r10
        and     $15, %r10               # r10 = n % 16   (scalar tail length)
        mov     %rdi, %r11
        shr     $4, %r11                # r11 = n / 16   (16-double blocks)
        # rdi == n is the row counter

        .p2align 4
.Lrow:
        # zero the 8 vector accumulators and the 2 scalar tail accumulators
        vxorpd  %ymm2, %ymm2, %ymm2     # scalar accumulator for A
        vxorpd  %ymm3, %ymm3, %ymm3     # scalar accumulator for B
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11

        mov     %r12, %r8               # x pointer for this row
        mov     %r11, %rax
        test    %rax, %rax
        jz      .Ltail

        .p2align 4
        # one block = 16 doubles = 4 chunks of 4 doubles
        # ymm4..ymm7  -> accumulators for (A row)*x
        # ymm8..ymm11 -> accumulators for (B row)*x
.Lblock:
        vmovupd  0(%r8), %ymm12
        vmovupd  0(%rsi), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm4, %ymm4
        vmovupd  0(%rdx), %ymm14
        vmulpd   %ymm12, %ymm14, %ymm14
        vaddpd   %ymm14, %ymm8, %ymm8

        vmovupd  32(%r8), %ymm12
        vmovupd  32(%rsi), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm5, %ymm5
        vmovupd  32(%rdx), %ymm14
        vmulpd   %ymm12, %ymm14, %ymm14
        vaddpd   %ymm14, %ymm9, %ymm9

        vmovupd  64(%r8), %ymm12
        vmovupd  64(%rsi), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm6, %ymm6
        vmovupd  64(%rdx), %ymm14
        vmulpd   %ymm12, %ymm14, %ymm14
        vaddpd   %ymm14, %ymm10, %ymm10

        vmovupd  96(%r8), %ymm12
        vmovupd  96(%rsi), %ymm13
        vmulpd   %ymm12, %ymm13, %ymm13
        vaddpd   %ymm13, %ymm7, %ymm7
        vmovupd  96(%rdx), %ymm14
        vmulpd   %ymm12, %ymm14, %ymm14
        vaddpd   %ymm14, %ymm11, %ymm11

        add     $128, %r8
        add     $128, %rsi
        add     $128, %rdx
        dec     %rax
        jnz     .Lblock

        .p2align 4
.Ltail:
        mov     %r10, %rax              # n % 16 remaining elements
        test    %rax, %rax
        jz      .Lreduce

        .p2align 4
.Ltailloop:
        vmovsd   (%rsi), %xmm12
        vmulsd   (%r8), %xmm12, %xmm12
        vaddsd   %xmm12, %xmm2, %xmm2
        vmovsd   (%rdx), %xmm13
        vmulsd   (%r8), %xmm13, %xmm13
        vaddsd   %xmm13, %xmm3, %xmm3
        add     $8, %rsi
        add     $8, %rdx
        add     $8, %r8
        dec     %rax
        jnz     .Ltailloop

        .p2align 4
.Lreduce:
        # horizontal sum of the four A accumulators
        vaddpd   %ymm5, %ymm4, %ymm4
        vaddpd   %ymm7, %ymm6, %ymm6
        vaddpd   %ymm6, %ymm4, %ymm4        # ymm4 = [P0,P1,P2,P3]
        vextractf128 $1, %ymm4, %xmm12
        vaddpd   %xmm12, %xmm4, %xmm12      # [P0+P2, P1+P3]
        vhaddpd  %xmm12, %xmm12, %xmm12
        vaddsd   %xmm2, %xmm12, %xmm12      # + tail sum  -> (A x)[i]

        # horizontal sum of the four B accumulators
        vaddpd   %ymm9, %ymm8, %ymm8
        vaddpd   %ymm11, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm8, %ymm8
        vextractf128 $1, %ymm8, %xmm13
        vaddpd   %xmm13, %xmm8, %xmm13
        vhaddpd  %xmm13, %xmm13, %xmm13
        vaddsd   %xmm3, %xmm13, %xmm13      # + tail sum  -> (B x)[i]

        vmovsd   %xmm12, (%rcx)             # tmp[i] = (A x)[i]
        vmulsd   %xmm0, %xmm12, %xmm12      # alpha * (A x)[i]
        vmulsd   %xmm1, %xmm13, %xmm13      # beta  * (B x)[i]
        vaddsd   %xmm13, %xmm12, %xmm12
        vmovsd   %xmm12, (%r9)              # y[i]

        add     $8, %rcx
        add     $8, %r9
        dec     %rdi
        jnz     .Lrow

        pop     %r12
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
