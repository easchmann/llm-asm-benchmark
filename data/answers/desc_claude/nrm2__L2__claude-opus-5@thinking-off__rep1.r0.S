    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
# Returns sqrt(sum x[i]^2) in xmm0.
#
# Simple (non-scaled) accumulation with 4 AVX accumulators over 16 doubles
# per iteration, then 4-wide, then scalar tail.

nrm2:
    vxorpd      %xmm0, %xmm0, %xmm0      # scalar accumulator / result
    testq       %rdi, %rdi
    jle         .Ldone_scalar

    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
    vxorpd      %ymm3, %ymm3, %ymm3
    vxorpd      %ymm4, %ymm4, %ymm4

    xorq        %rax, %rax               # index i

    # ---- main loop: 16 doubles per iteration ----
    movq        %rdi, %rcx
    andq        $-16, %rcx                # rcx = n rounded down to mult of 16
    jz          .Lafter16

.Lloop16:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmovupd     32(%rsi,%rax,8), %ymm6
    vmovupd     64(%rsi,%rax,8), %ymm7
    vmovupd     96(%rsi,%rax,8), %ymm8
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3
    vfmadd231pd %ymm8, %ymm8, %ymm4
    addq        $16, %rax
    cmpq        %rcx, %rax
    jb          .Lloop16

.Lafter16:
    # ---- 4-double loop ----
    movq        %rdi, %rcx
    andq        $-4, %rcx
    cmpq        %rcx, %rax
    jae         .Lafter4

.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm5
    vfmadd231pd %ymm5, %ymm5, %ymm1
    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lloop4

.Lafter4:
    # ---- reduce vector accumulators ----
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm0

    # ---- scalar tail ----
    cmpq        %rdi, %rax
    jae         .Ldone

.Ltail:
    vmovsd      (%rsi,%rax,8), %xmm5
    vfmadd231sd %xmm5, %xmm5, %xmm0
    incq        %rax
    cmpq        %rdi, %rax
    jb          .Ltail

.Ldone:
    vzeroupper
.Ldone_scalar:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
