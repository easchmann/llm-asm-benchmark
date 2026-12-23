.text
.globl nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# System V AMD64: n in rdi, x in rsi, return in xmm0
nrm2:
    vpxor  %xmm0, %xmm0, %xmm0      # accumulator (128-bit, 4 doubles)

    mov    %rdi, %rcx
    shr    $2, %rcx
    jz     .Lnrem

.Lloop4:
    vmovupd (%rsi), %xmm2
    vfmadd231pd %xmm2, %xmm2, %xmm0
    add    $32, %rsi
    dec    %rcx
    jnz    .Lloop4

.Lnrem:
    and    $3, %rdi
    jz     .Lred

.Lloop1:
    vmovsd  (%rsi), %xmm2
    vfmadd231sd %xmm2, %xmm2, %xmm0
    add    $8, %rsi
    dec    %rdi
    jnz    .Lloop1

.Lred:
    # xmm0 = [a, b, c, d]
    vhaddpd  %xmm0, %xmm0, %xmm0    # [a+b, c+d, a+b, c+d]
    vpermilpd $0x01, %xmm0, %xmm1   # swap halves
    vaddsd   %xmm1, %xmm0, %xmm0    # sum
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
