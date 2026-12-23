    .text
    .globl spark_riemann
    .type spark_riemann,@function

# SIDE ptr, base : computes U (base+0..32), F (base+40..72), S (base+80..128)
.macro SIDE ptr, base
    movsd 0(\ptr), %xmm1
    movsd 8(\ptr), %xmm2
    movsd 16(\ptr), %xmm3
    movsd 24(\ptr), %xmm4
    movsd 32(\ptr), %xmm5
    movsd 40(\ptr), %xmm6
    mulsd %xmm5, %xmm6
    divsd %xmm1, %xmm6
    sqrtsd %xmm6, %xmm6
    movapd %xmm2, %xmm7
    mulsd %xmm2, %xmm7
    movapd %xmm3, %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm7
    movapd %xmm4, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm7
    movsd .Lhalf(%rip), %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm10, %xmm7
    addsd 48(\ptr), %xmm7
    movsd %xmm1, \base+80(%rsp)
    movsd %xmm2, \base+88(%rsp)
    movsd %xmm3, \base+96(%rsp)
    movsd %xmm4, \base+104(%rsp)
    movsd %xmm5, \base+112(%rsp)
    movsd %xmm6, \base+120(%rsp)
    movsd %xmm7, \base+128(%rsp)
    movapd %xmm1, %xmm11
    mulsd %xmm2, %xmm11          # rho*u
    movapd %xmm1, %xmm12
    mulsd %xmm3, %xmm12          # rho*v
    movapd %xmm1, %xmm13
    mulsd %xmm4, %xmm13          # rho*w
    movsd %xmm1, \base+0(%rsp)
    movsd %xmm11, \base+8(%rsp)
    movsd %xmm12, \base+16(%rsp)
    movsd %xmm13, \base+24(%rsp)
    movsd %xmm7, \base+32(%rsp)
    movsd %xmm11, \base+40(%rsp)
    movapd %xmm11, %xmm14
    mulsd %xmm2, %xmm14
    addsd %xmm5, %xmm14
    movsd %xmm14, \base+48(%rsp)
    movapd %xmm11, %xmm14
    mulsd %xmm3, %xmm14
    movsd %xmm14, \base+56(%rsp)
    movapd %xmm11, %xmm14
    mulsd %xmm4, %xmm14
    movsd %xmm14, \base+64(%rsp)
    addsd %xmm5, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, \base+72(%rsp)
.endm

# CHK addr : jump to zero flux if 0 < x < tiny
.macro CHK addr
    movsd \addr, %xmm1
    xorpd %xmm10, %xmm10
    ucomisd %xmm10, %xmm1
    jbe 1f
    ucomisd %xmm0, %xmm1
    jb .Lzero
1:
.endm

spark_riemann:
    subq $280, %rsp
    leaq 1(%rdi), %rdi
    leaq 56(%rsi), %r10          # right state ptr (qm cell f)
                                 # rdx = left state ptr (qp cell f-1)
.Lloop:
    CHK (%rdx)
    CHK 32(%rdx)
    CHK (%r10)
    CHK 32(%r10)

    SIDE %rdx, 0
    SIDE %r10, 136

    movsd 88(%rsp), %xmm8
    subsd 120(%rsp), %xmm8
    movsd 224(%rsp), %xmm10
    subsd 256(%rsp), %xmm10
    minsd %xmm10, %xmm8          # SL
    movsd 88(%rsp), %xmm9
    addsd 120(%rsp), %xmm9
    movsd 224(%rsp), %xmm10
    addsd 256(%rsp), %xmm10
    maxsd %xmm10, %xmm9          # SR

    testq %r8, %r8
    jz .Lhllc
    movq (%rcx), %rax
    orq 8(%rcx), %rax
    jnz .Lhlle

.Lhllc:
    xorpd %xmm10, %xmm10
    ucomisd %xmm10, %xmm8
    jae .Lcopyl
    movsd 88(%rsp), %xmm1
    movsd 80(%rsp), %xmm2
    movapd %xmm8, %xmm3
    subsd %xmm1, %xmm3           # aL
    movapd %xmm2, %xmm4
    mulsd %xmm3, %xmm4           # rhoL*aL
    movsd 8(%rsp), %xmm5
    mulsd %xmm3, %xmm5           # rhoL*uL*aL
    movapd %xmm9, %xmm6
    subsd 224(%rsp), %xmm6       # aR
    movsd 216(%rsp), %xmm7
    mulsd %xmm6, %xmm7           # rhoR*aR
    movsd 144(%rsp), %xmm11
    mulsd %xmm6, %xmm11          # rhoR*uR*aR
    subsd %xmm5, %xmm11
    addsd 112(%rsp), %xmm11
    subsd 248(%rsp), %xmm11
    subsd %xmm4, %xmm7
    divsd %xmm7, %xmm11
    movapd %xmm11, %xmm14        # qs
    movapd %xmm14, %xmm15
    subsd %xmm1, %xmm15
    mulsd %xmm4, %xmm15
    addsd 112(%rsp), %xmm15      # ps
    ucomisd %xmm10, %xmm14
    jae .Lleft
    ucomisd %xmm10, %xmm9
    jae .Lright
    jmp .Lcopyr
.Lleft:
    movq %rsp, %rax
    movapd %xmm8, %xmm13
    jmp .Lstar
.Lright:
    leaq 136(%rsp), %rax
    movapd %xmm9, %xmm13
.Lstar:
    movsd 88(%rax), %xmm1        # u
    movsd 80(%rax), %xmm2        # rho
    movapd %xmm13, %xmm3
    subsd %xmm1, %xmm3
    movapd %xmm13, %xmm4
    subsd %xmm14, %xmm4          # d
    divsd %xmm4, %xmm3           # r
    # k0
    movapd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movapd %xmm5, %xmm6
    subsd 0(%rax), %xmm5
    mulsd %xmm13, %xmm5
    addsd 40(%rax), %xmm5
    movsd %xmm5, 0(%r9)
    # k1
    mulsd %xmm14, %xmm6
    subsd 8(%rax), %xmm6
    mulsd %xmm13, %xmm6
    addsd 48(%rax), %xmm6
    movsd %xmm6, 8(%r9)
    # k2
    movsd 16(%rax), %xmm5
    mulsd %xmm3, %xmm5
    subsd 16(%rax), %xmm5
    mulsd %xmm13, %xmm5
    addsd 56(%rax), %xmm5
    movsd %xmm5, 16(%r9)
    # k3
    movsd 24(%rax), %xmm5
    mulsd %xmm3, %xmm5
    subsd 24(%rax), %xmm5
    mulsd %xmm13, %xmm5
    addsd 64(%rax), %xmm5
    movsd %xmm5, 24(%r9)
    # k4
    movapd %xmm15, %xmm6
    mulsd %xmm14, %xmm6
    movsd 112(%rax), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm4, %xmm6
    movsd 128(%rax), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm6, %xmm5
    subsd 32(%rax), %xmm5
    mulsd %xmm13, %xmm5
    addsd 72(%rax), %xmm5
    movsd %xmm5, 32(%r9)
    jmp .Lnext

.Lhlle:
    xorpd %xmm10, %xmm10
    ucomisd %xmm10, %xmm8
    ja .Lcopyl
    ucomisd %xmm9, %xmm10
    ja .Lcopyr
    movapd %xmm9, %xmm11
    subsd %xmm8, %xmm11          # SR-SL
    movapd %xmm9, %xmm12
    mulsd %xmm8, %xmm12          # SR*SL
.irp k,0,8,16,24,32
    movapd %xmm9, %xmm1
    mulsd 40+\k(%rsp), %xmm1
    movapd %xmm8, %xmm2
    mulsd 176+\k(%rsp), %xmm2
    subsd %xmm2, %xmm1
    movsd 136+\k(%rsp), %xmm3
    subsd \k(%rsp), %xmm3
    mulsd %xmm12, %xmm3
    addsd %xmm3, %xmm1
    divsd %xmm11, %xmm1
    movsd %xmm1, \k(%r9)
.endr
    jmp .Lnext

.Lcopyl:
.irp k,0,8,16,24,32
    movsd 40+\k(%rsp), %xmm1
    movsd %xmm1, \k(%r9)
.endr
    jmp .Lnext

.Lcopyr:
.irp k,0,8,16,24,32
    movsd 176+\k(%rsp), %xmm1
    movsd %xmm1, \k(%r9)
.endr
    jmp .Lnext

.Lzero:
    xorpd %xmm1, %xmm1
.irp k,0,8,16,24,32
    movsd %xmm1, \k(%r9)
.endr

.Lnext:
    addq $56, %rdx
    addq $56, %r10
    addq $8, %rcx
    addq $40, %r9
    decq %rdi
    jnz .Lloop
    addq $280, %rsp
    ret

    .size spark_riemann,.-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
