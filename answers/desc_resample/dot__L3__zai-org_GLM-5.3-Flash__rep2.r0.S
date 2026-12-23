    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
# System V AMD64: n -> rdi, x -> rsi, y -> rdx, return in xmm0
    .p2align 4
dot:
    # xmm3 (low 128-bit view) is used as the vector accumulator
    vxorpd      %xmm3, %xmm3, %xmm3

    .p2align 4
.Lloop4:
    cmpl        $4, %edi
    jb          .Ltail
    vmovupd     (%rsi), %ymm1           # x[i..i+3]
    vmovupd     (%rdx), %ymm2           # y[i..i+3]
    vmulpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm1, %ymm3, %ymm3
    addq        $32, %rsi
    addq        $32, %rdx
    subl        $4, %edi
    jmp         .Lloop4

.Ltail:
    testl       %edi, %edi
    je          .Lreduce
    .p2align 4
.Lloop1:
    vmovsd      (%rsi), %xmm1           # x[i]
    vmulsd      (%rdx), %xmm1, %xmm1    # x[i] * y[i]
    vaddsd      %xmm1, %xmm3, %xmm3     # accumulate in low lane
    addq        $8, %rsi
    addq        $8, %rdx
    decl        %edi
    jne         .Lloop1

.Lreduce:
    # xmm3 = [p0, p1, p2, p3] (partial sums)
    vextractf128 $1, %ymm3, %xmm1        # xmm1 = [p2, p3]
    vaddpd      %xmm1, %xmm3, %xmm3     # xmm3 = [p0+p2, p1+p3]
    vhaddpd     %xmm3, %xmm3, %xmm3     # xmm3 = [total, total]
    vmovapd     %xmm3, %xmm0            # return in xmm0
    vzeroupper
    ret

    .size   dot, .-dot
