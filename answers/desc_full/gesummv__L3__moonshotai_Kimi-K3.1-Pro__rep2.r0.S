        .text
        .globl  gesummv
        .type   gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# Arguments:
#   rdi   = n
#   xmm0  = alpha
#   xmm1  = beta
#   rsi   = A
#   rdx   = B
#   rcx   = tmp (not needed)
#   r8    = x
#   r9    = y

gesummv:
        movq    %rdi, %r10              # number of rows remaining
        movq    %rdi, %r11
        shlq    $3, %r11                # row size in bytes

        movq    %rdi, %rcx
        andq    $-4, %rcx               # largest multiple of 4 <= n

        .p2align 4
.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2     # four partial sums for A*x
        vxorpd  %ymm3, %ymm3, %ymm3     # four partial sums for B*x
        xorl    %eax, %eax              # column index

        .p2align 4
.Lvector_test:
        cmpq    %rcx, %rax
        jae     .Lreduce

        vmovupd (%r8,%rax,8), %ymm6     # x[j:j+4]

        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd (%rdx,%rax,8), %ymm5
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $4, %rax
        jmp     .Lvector_test

.Lreduce:
        # Horizontally reduce the four A partial sums into xmm2[0].
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        # Horizontally reduce the four B partial sums into xmm3[0].
        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        # Handle the remaining zero to three columns.
        .p2align 4
.Ltail_test:
        cmpq    %rdi, %rax
        jae     .Lscale

        vmovsd  (%r8,%rax,8), %xmm6

        vmovsd  (%rsi,%rax,8), %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vmovsd  (%rdx,%rax,8), %xmm5
        vmulsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

        incq    %rax
        jmp     .Ltail_test

.Lscale:
        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot(A row, x)
        vmulsd  %xmm1, %xmm3, %xmm3     # beta  * dot(B row, x)
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)

        addq    $8, %r9                 # advance to next y element
        addq    %r11, %rsi              # advance to next A row
        addq    %r11, %rdx              # advance to next B row
        decq    %r10
        jne     .Lrow_loop

        vzeroupper
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
