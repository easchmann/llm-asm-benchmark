# jacobi1d(tsteps, n, A, B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
# Each outer iteration consists of two half-steps: A->B then B->A,
# so after 2*tsteps half-steps the pointers are back in place and
# both A and B have been updated tsteps times.
    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    # rdi = 2 * tsteps (number of half-steps)
    add     rdi, rdi
    # r8 = 1 + ((n - 2) & -4) : end of the 4-wide vector part (i in [1, r8))
    lea     r8, [rsi - 2]
    and     r8, -4
    lea     r8, [r8 + 1]
    # r9 = n - 1 : one past the last interior index (i in [1, n-2])
    lea     r9, [rsi - 1]
    # ymm2 / xmm2 = 3.0 broadcast
    vbroadcastsd ymm2, [rip + .LC3]

.halfstep:
    test    rdi, rdi
    je      .done
    mov     eax, 1              # i = 1
    cmp     rax, r8
    jae     .scalar

.vloop:                         # B[i..i+3] = (src[i-1] + src[i] + src[i+1])/3
    vmovupd ymm0, [rdx + 8*rax - 8]
    vaddpd  ymm0, ymm0, [rdx + 8*rax]
    vaddpd  ymm0, ymm0, [rdx + 8*rax + 8]
    vdivpd  ymm0, ymm0, ymm2
    vmovupd [rcx + 8*rax], ymm0
    add     rax, 4
    cmp     rax, r8
    jb      .vloop

.scalar:                        # remaining interior elements one at a time
    cmp     rax, r9
    jae     .swap
.sloop:
    vmovsd  xmm0, [rdx + 8*rax - 8]
    vaddsd  xmm0, xmm0, [rdx + 8*rax]
    vaddsd  xmm0, xmm0, [rdx + 8*rax + 8]
    vdivsd  xmm0, xmm0, xmm2
    vmovsd  [rcx + 8*rax], xmm0
    inc     rax
    cmp     rax, r9
    jb      .sloop

.swap:                          # src <-> dst, next half-step
    xchg    rdx, rcx
    dec     rdi
    jmp     .halfstep

.done:
    vzeroupper
    ret

    .section .rodata
    .align 8
.LC3:
    .quad 0x4008000000000000        # 3.0
