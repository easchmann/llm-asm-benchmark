.globl dot
.text
dot:
    /* rdi = n, rsi = x, rdx = y */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rcx, %rcx

    movq %rdi, %rax
    andq $-8, %rax          /* number processed in groups of 8 */

    testq %rax, %rax
    jz .Ltail_setup

.Lloop8:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vmovupd (%rdx,%rcx,8), %ymm4
    vmovupd 32(%rdx,%rcx,8), %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm0
    vfmadd231pd %ymm3, %ymm5, %ymm1
    addq $8, %rcx
    cmpq %rax, %rcx
    jb .Lloop8

.Ltail_setup:
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ltail:
    cmpq %rdi, %rcx
    jge .Ldone
    vmovsd (%rsi,%rcx,8), %xmm2
    vmovsd (%rdx,%rcx,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    incq %rcx
    jmp .Ltail

.Ldone:
    vzeroupper
    ret
