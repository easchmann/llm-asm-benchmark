	.text
	.globl	nrm2
	.type	nrm2, @function

nrm2:
    movq    %rsi, %rax              # rax = x pointer
    vpxor   %ymm0, %ymm0, %ymm0     # accumulator = 0

    # Split n into (n/4) full groups and (n%4) remainder
    movq    %rdi, %rdx
    andl    $3, %edx                # edx = n % 4
    shrq    $2, %rdi                # rdi = n / 4

    # Main loop: 4 doubles per iteration
    testq   %rdi, %rdi
    jz      .Lremainder

.Lmain:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rax
    decq    %rdi
    jnz     .Lmain

.Lremainder:
    # Process remaining 0-3 elements (scalar)
    testl   %edx, %edx
    jz      .Lsumup

.Lrem_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    decl    %edx
    jnz     .Lrem_loop

.Lsumup:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1      # xmm1 = upper half
    vaddpd    %xmm1, %xmm0, %xmm1      # xmm1 = [s0+s2, s1+s3]
    vshufpd   $1, %xmm1, %xmm1, %xmm2  # xmm2 = [s1+s3, s0+s2]
    vaddpd    %xmm2, %xmm1, %xmm1      # xmm1 = [total, total]
    vmoveupd  %xmm1, %xmm0             # xmm0 = total
    vsqrtsd   %xmm0, %xmm0, %xmm0      # result = sqrt(total)

    vzeroupper
    ret

	.size	nrm2, .-nrm2
