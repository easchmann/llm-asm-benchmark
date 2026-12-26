	.text
	.globl	nrm2
	.type	nrm2, @function

nrm2:
    mov     rax, rsi              # rax = x pointer
    mov     rcx, rdi              # rcx = n

    vpxor   ymm0, ymm0, ymm0     # accumulator = 0

    # Split n into (n/4) full groups and (n%4) remainder
    mov     rdx, rdi
    and     rdx, rdx, 3          # rdx = n % 4
    shr     rdi, 2               # rdi = n / 4

    # Main loop: 4 doubles per iteration
    test    rdi, rdi
    jz      .Lremainder

.Lmain:
    vmovupd ymm1, [rax]
    vmulpd  ymm1, ymm1, ymm1
    vaddpd  ymm0, ymm0, ymm1
    add     rax, 32
    dec     rdi
    jnz     .Lmain

.Lremainder:
    # Process remaining 0-3 elements (scalar)
    test    rdx, rdx
    jz      .Lsumup

.Lrem_loop:
    vmovsd  xmm1, [rax]
    vmulsd  xmm1, xmm1, xmm1
    vaddsd  xmm0, xmm0, xmm1
    add     rax, 8
    dec     rdx
    jnz     .Lrem_loop

.Lsumup:
    # Horizontal sum of ymm0 = [s0, s1, s2, s3]
    vextractf128  xmm1, ymm0, 1      # xmm1 = [s2, s3]
    vaddpd        xmm1, xmm0, xmm1   # xmm1 = [s0+s2, s1+s3]
    vshufpd       xmm2, xmm1, xmm1, 1  # xmm2 = [s1+s3, s0+s2]
    vaddpd        xmm1, xmm1, xmm2     # xmm1 = [total, total]
    vmovsd        xmm0, xmm1, 0        # xmm0 = total
    vsqrtsd       xmm0, xmm0, xmm0     # result = sqrt(total)

    vzeroupper
    ret

	.size	nrm2, .-nrm2
