# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, x86-64 System V
# Uses AVX (no FMA, no AVX-512). Result in xmm0 (low double).

    .globl  nrm2
    .text
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # ymm1: main vector accumulator, ymm2: scratch
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2

    # rax = number of full 4-element blocks = n >> 2
    # rcx = leftover elements = n & 3
    mov     %rdi, %rax
    shr     $2, %rax
    mov     %rdi, %rcx
    and     $3, %rcx

    # ---- main vector loop: 4 doubles per iteration ----
.Lmain:
    vmovupd (%rsi), %ymm2          # load x[i..i+3]
    vmulpd  %ymm2, %ymm2, %ymm2    # square in place
    vaddpd  %ymm2, %ymm1, %ymm1    # accumulate
    add     $32, %rsi              # advance pointer (4 * 8 bytes)
    dec     %rax
    jnz     .Lmain

    # ---- scalar tail loop: 0..3 leftover doubles ----
    vxorpd  %xmm3, %xmm3, %xmm3    # scalar accumulator
.Ltail:
    vmovsd  (%rsi), %xmm2          # load one double
    vmulsd  %xmm2, %xmm2, %xmm2    # square it
    vaddsd  %xmm2, %xmm3, %xmm3    # accumulate
    add     $8, %rsi
    dec     %rcx
    jnz     .Ltail

    # fold tail sum into low lane of ymm1
    vaddsd  %xmm3, %xmm1, %xmm1

    # ---- horizontal reduction: ymm1 -> scalar in xmm0 ----
    vextractf128 $1, %ymm1, %xmm0  # xmm0 = [e2, e3]
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = [e0+e1+tail, e2+e3]
    vhaddpd %xmm0, %xmm0, %xmm0    # both lanes = total sum
    vsqrtsd %xmm0, %xmm0, %xmm0    # sqrt of the sum of squares

    vzeroupper
    ret
    .size   nrm2, .-nrm2
