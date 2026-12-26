# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, x86-64 System V
#
# rdi = n, rsi = x (pointer to n doubles)
# Returns sqrt(sum(x[i]^2)) in xmm0.

    .text
    .globl nrm2
    .align 16
nrm2:
    # Zero vector accumulator (4 doubles in ymm0)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    # rcx = number of 4-element blocks, r8 = tail element count
    mov     %rdi, %r8
    and     $3, %r8
    mov     %rdi, %rcx
    shr     $2, %rcx

    # Skip the vector loop entirely when n < 4
    # (previously, dec on a zero counter made the loop run with rcx = -1,
    #  reading far beyond the array -> SIGSEGV)
    test    %rcx, %rcx
    jz      .Ltail

.Lloop:
    vmovupd (%rsi), %ymm1          # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1    # square them
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add     $32, %rsi
    dec     %rcx
    jnz     .Lloop

.Ltail:
    test    %r8, %r8
    jz      .Lhadd
.Ltail_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0           # accumulate tail squares into lane 0
    add     $8, %rsi
    dec     %r8
    jnz     .Ltail_loop

.Lhadd:
    # Horizontal pair-sum within 128-bit lanes:
    # xmm0 = (s0+s1, s2+s3, s0+s1, s2+s3)
    vhaddpd %ymm0, %ymm0, %ymm0

    # Final horizontal add: lane0 = (s0+s1) + (s2+s3)
    movhlps %xmm0, %xmm3
    addsd   %xmm3, %xmm0

    # Square root
    sqrtsd  %xmm0, %xmm0

    vzeroupper
    ret
