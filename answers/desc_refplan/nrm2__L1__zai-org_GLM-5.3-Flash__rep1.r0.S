# double nrm2(long n, const double *x)
# System V AMD64, GNU assembler, AT&T syntax.
# n in rdi, x in rsi, result in xmm0.

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # rax = n & -4  (count of elements processed in the vector loop)
    mov     rax, rdi
    and     rax, -4

    vxorpd  ymm0, ymm0, ymm0        # vector accumulator of squares

    # ---- vector loop: 4 doubles per iteration ----
    xor     ecx, ecx                # i = 0
.Lvec:
    cmp     rcx, rax
    jae     .Lreduce
    vmovupd ymm1, [rsi + rcx*8]     # x[i..i+3]
    vmulpd  ymm1, ymm1, ymm1        # square each element
    vaddpd  ymm0, ymm0, ymm1        # accumulate
    add     rcx, 4
    jmp     .Lvec

    # ---- reduce the 4 lanes of ymm0 into the low lane of xmm0 ----
.Lreduce:
    vextractf128 xmm1, ymm0, 1      # upper two lanes
    vaddpd  xmm0, xmm0, xmm1        # xmm0 = { s0+s2, s1+s3 }
    vmovhlps xmm1, xmm1, xmm0       # xmm1 = { s1+s3, - }
    vaddsd  xmm0, xmm0, xmm1        # xmm0 = total sum of squares

    # ---- scalar loop for the tail (n % 4 elements) ----
.Ltail:
    cmp     rcx, rdi
    jae     .Ldone
    vmovsd  xmm1, [rsi + rcx*8]     # x[i]
    vmulsd  xmm1, xmm1, xmm1        # square it
    vaddsd  xmm0, xmm0, xmm1        # accumulate
    inc     rcx
    jmp     .Ltail

.Ldone:
    vsqrtsd xmm0, xmm0, xmm0        # sqrt of the sum of squares
    vzeroupper
    ret
    .size nrm2, .-nrm2
