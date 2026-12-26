# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# for each row i:
#     tmp[i] = sum_j A[i][j] * x[j]
#     y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
#
# GNU as, AT&T syntax, x86-64 System V. AVX only (no FMA3, no AVX-512).

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Register map:
        #   rdi : n (kept for inner-loop bounds)
        #   xmm14: alpha   xmm15: beta
        #   r12 : current A row pointer    r13 : current B row pointer
        #   r14 : x base pointer           rbp : current tmp pointer
        #   r15 : current y pointer        rbx : end limit (A + 8*n*n)
        #   r11 : 8*n (row stride)         r10 : mask = n & ~3
        #   rcx : inner loop index j       xmm4/xmm5 : scalar tail accumulators
        #   ymm0/ymm1 : A dot accumulators ymm2/ymm3 : B dot accumulators
        vmovapd %xmm0, %xmm14
        vmovapd %xmm1, %xmm15
        mov     %rsi, %r12
        mov     %rdx, %r13
        mov     %rcx, %rbp
        mov     %r8,  %r14
        mov     %r9,  %r15

        # rbx = A + 8*n*n   (all in 64-bit, no 32-bit truncation)
        mov     %rdi, %rax
        sal     $3, %rax
        imul    %rdi, %rax
        lea     (%r12,%rax), %rbx

        # r11 = 8*n (per-row stride for A and B)
        mov     %rdi, %r11
        sal     $3, %r11

        # r10 = n & ~3 (number of elements covered by the vector loop)
        mov     %rdi, %r10
        and     $-4, %r10

.Louter:
        # per-row: zero all accumulators
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm5, %xmm5, %xmm5
        xor     %rcx, %rcx
        jmp     .Lvchk

.Lvloop:
        # A block * x block -> accA0
        vmovupd (%r12,%rcx,8), %ymm4
        vmovupd (%r14,%rcx,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        # B block * x block -> accB0
        vmovupd (%r13,%rcx,8), %ymm7
        vmulpd  %ymm7, %ymm5, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        add     $4, %rcx
.Lvchk:
        cmp     %r10, %rcx
        jb      .Lvloop

        # scalar tail: j = mask .. n-1 (skipped when n % 4 == 0)
        cmp     %rdi, %rcx
        jae     .Lreduce
.Ltail:
        vmovsd  (%r12,%rcx,8), %xmm6
        vmulsd  (%r14,%rcx,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        vmovsd  (%r13,%rcx,8), %xmm6
        vmulsd  (%r14,%rcx,8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        inc     %rcx
        cmp     %rdi, %rcx
        jb      .Ltail

.Lreduce:
        # horizontal reduce A: ymm0+ymm1 + tail xmm4 -> xmm6
        vaddpd          %ymm1, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm6
        vaddpd          %xmm0, %xmm6, %xmm6
        vunpckhpd       %xmm6, %xmm6, %xmm7
        vaddsd          %xmm7, %xmm6, %xmm6
        vaddsd          %xmm4, %xmm6, %xmm6
        # horizontal reduce B: ymm2+ymm3 + tail xmm5 -> xmm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vextractf128    $1, %ymm2, %xmm0
        vaddpd          %xmm2, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm7
        vaddsd          %xmm7, %xmm0, %xmm0     # xmm0 = full B-row sum
        vaddsd          %xmm5, %xmm0, %xmm0     # add scalar tail for B
        # store tmp[i] = A-row dot product
        vmovsd  %xmm6, (%rbp)
        add     $8, %rbp
        # y[i] = alpha * tmp[i] + beta * B-row dot product
        vmulsd  %xmm14, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        vmovsd  %xmm6, (%r15)
        add     $8, %r15
        # advance row pointers by 8*n
        add     %r11, %r12
        add     %r11, %r13
        cmp     %rbx, %r12
        jne     .Louter

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   gesummv, .-gesummv
