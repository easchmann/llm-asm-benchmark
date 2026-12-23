// spark_riemann: HLLC/HLLE Riemann solver
// void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
//                     long hybrid, double tiny, double *flux)

.globl spark_riemann
.text
.align 16
spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9
    sub  $400, %rsp

    // Frame offsets from rsp:
    //  0   tiny         8   n           16  qm          24  qp
    //  32  shock        40  hybrid      48  flux        56  f
    //  64  rhoL  72 uL  80 vL  88 wL  96 pL  104 gammaL 112 einL
    //  120 rhoR  128 uR 136 vR 144 wR 152 pR 160 gammaR 168 einR
    //  176 csL   184 csR  192 SL  200 SR
    //  208 EL    216 ER
    //  224..264  FL[0..4]
    //  264..304  FR[0..4]
    //  304..344  UL[0..4]
    //  344..384  UR[0..4]
    //  384 qs    392 ps

    movsd %xmm0, 0(%rsp)
    mov %rdi, 8(%rsp)
    mov %rsi, 16(%rsp)
    mov %rdx, 24(%rsp)
    mov %rcx, 32(%rsp)
    mov %r8,  40(%rsp)
    mov 400(%rsp), %rax
    mov %rax, 48(%rsp)

    movq $0, 56(%rsp)

.Lface_loop:
    mov 56(%rsp), %rbx
    mov 8(%rsp), %rax
    cmp %rax, %rbx
    jg .Lface_done

    mov %rbx, %rax
    imul $56, %rax, %rax
    mov 24(%rsp), %rsi
    add %rax, %rsi               // leftbase (qp)

    mov %rbx, %rax
    add $1, %rax
    imul $56, %rax, %rax
    mov 16(%rsp), %rdx
    add %rax, %rdx                // rightbase (qm)

    movsd 0(%rsi), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd 8(%rsi), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd 16(%rsi), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 24(%rsi), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 32(%rsi), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 40(%rsi), %xmm0
    movsd %xmm0, 104(%rsp)
    movsd 48(%rsi), %xmm0
    movsd %xmm0, 112(%rsp)

    movsd 0(%rdx), %xmm0
    movsd %xmm0, 120(%rsp)
    movsd 8(%rdx), %xmm0
    movsd %xmm0, 128(%rsp)
    movsd 16(%rdx), %xmm0
    movsd %xmm0, 136(%rsp)
    movsd 24(%rdx), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 32(%rdx), %xmm0
    movsd %xmm0, 152(%rsp)
    movsd 40(%rdx), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 48(%rdx), %xmm0
    movsd %xmm0, 168(%rsp)

    mov 48(%rsp), %r15
    mov %rbx, %rax
    imul $40, %rax, %rax
    add %rax, %r15

    // ---- tiny check ----
    movsd 0(%rsp), %xmm15
    xorpd %xmm1, %xmm1
    xor %eax, %eax

    movsd 64(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jbe 1f
    comisd %xmm0, %xmm15
    jbe 1f
    mov $1, %eax
1:
    movsd 120(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jbe 2f
    comisd %xmm0, %xmm15
    jbe 2f
    mov $1, %eax
2:
    movsd 96(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jbe 3f
    comisd %xmm0, %xmm15
    jbe 3f
    mov $1, %eax
3:
    movsd 152(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jbe 4f
    comisd %xmm0, %xmm15
    jbe 4f
    mov $1, %eax
4:
    test %eax, %eax
    jz .Lcompute

    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r15)
    movsd %xmm0, 8(%r15)
    movsd %xmm0, 16(%r15)
    movsd %xmm0, 24(%r15)
    movsd %xmm0, 32(%r15)
    jmp .Lface_next

.Lcompute:
    movsd 104(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    divsd 64(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 176(%rsp)

    movsd 160(%rsp), %xmm0
    mulsd 152(%rsp), %xmm0
    divsd 120(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 184(%rsp)

    movsd 72(%rsp), %xmm0
    subsd 176(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    subsd 184(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 192(%rsp)

    movsd 72(%rsp), %xmm0
    addsd 176(%rsp), %xmm0
    movsd 128(%rsp), %xmm1
    addsd 184(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 200(%rsp)

    movsd 72(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 64(%rsp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)

    movsd 128(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 136(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 144(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 120(%rsp), %xmm0
    mulsd .Lhalf(%rip), %xmm0
    addsd 168(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)

    movsd 64(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)

    movsd 120(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 136(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 120(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)

    movsd 312(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 312(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 320(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    movsd 328(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 208(%rsp), %xmm0
    addsd 96(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)

    movsd 352(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 352(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    addsd 152(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 360(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 368(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 216(%rsp), %xmm0
    addsd 152(%rsp), %xmm0
    mulsd 128(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)

    mov 40(%rsp), %rax
    test %rax, %rax
    jz .Ldo_hllc

    mov 32(%rsp), %rcx
    mov %rbx, %rax
    mov (%rcx, %rax, 8), %rdx
    mov %rbx, %rax
    add $1, %rax
    mov (%rcx, %rax, 8), %rsi
    or %rdx, %rsi
    test %rsi, %rsi
    jnz .Ldo_hlle
    jmp .Ldo_hllc

.Ldo_hlle:
    movsd 192(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhlle_left

    movsd 200(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhlle_right

    movsd 200(%rsp), %xmm2
    movsd 192(%rsp), %xmm3
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, 384(%rsp)

    mov $0, %ecx
.Lhlle_loop:
    mov %rcx, %rax
    lea 224(%rsp), %r8
    movsd (%r8, %rax, 8), %xmm5
    mulsd %xmm2, %xmm5
    lea 264(%rsp), %r8
    movsd (%r8, %rax, 8), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    lea 344(%rsp), %r8
    movsd (%r8, %rax, 8), %xmm7
    lea 304(%rsp), %r8
    movsd (%r8, %rax, 8), %xmm8
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm9
    mulsd %xmm3, %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm5
    divsd 384(%rsp), %xmm5
    movsd %xmm5, (%r15, %rax, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhlle_loop
    jmp .Lface_next

.Lhlle_left:
    lea 224(%rsp), %rsi
    mov $0, %ecx
.Lhl1:
    mov %rcx, %rax
    movsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhl1
    jmp .Lface_next

.Lhlle_right:
    lea 264(%rsp), %rsi
    mov $0, %ecx
.Lhl2:
    mov %rcx, %rax
    movsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lhl2
    jmp .Lface_next

.Ldo_hllc:
    movsd 192(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_left_flux

    movsd 200(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lhllc_right_flux

    movsd 200(%rsp), %xmm0
    subsd 128(%rsp), %xmm0
    movsd %xmm0, %xmm1
    mulsd 120(%rsp), %xmm1
    movsd %xmm1, %xmm2
    mulsd 128(%rsp), %xmm1

    movsd 192(%rsp), %xmm3
    subsd 72(%rsp), %xmm3
    movsd %xmm3, %xmm4
    mulsd 64(%rsp), %xmm4
    movsd %xmm4, %xmm5
    mulsd 72(%rsp), %xmm4

    subsd %xmm4, %xmm1
    movsd 96(%rsp), %xmm6
    addsd %xmm6, %xmm1
    subsd 152(%rsp), %xmm1

    movsd %xmm2, %xmm7
    subsd %xmm5, %xmm7

    divsd %xmm7, %xmm1
    movsd %xmm1, 384(%rsp)

    movsd 384(%rsp), %xmm0
    subsd 72(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd 96(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)

    xorpd %xmm1, %xmm1
    movsd 384(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lhllc_star_left_real

    movsd 200(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lhllc_star_right_real
    jmp .Lhllc_right_flux

.Lhllc_left_flux:
    lea 224(%rsp), %rsi
    mov $0, %ecx
.Lcf1:
    mov %rcx, %rax
    movsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcf1
    jmp .Lface_next

.Lhllc_right_flux:
    lea 264(%rsp), %rsi
    mov $0, %ecx
.Lcf2:
    mov %rcx, %rax
    movsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    inc %rcx
    cmp $5, %rcx
    jl .Lcf2
    jmp .Lface_next

.Lhllc_star_left_real:
    movsd 192(%rsp), %xmm10
    movsd 384(%rsp), %xmm11

    movsd %xmm10, %xmm0
    subsd 72(%rsp), %xmm0
    movsd %xmm10, %xmm1
    subsd %xmm11, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2

    movsd 64(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm11, %xmm4
    movsd 64(%rsp), %xmm5
    mulsd 80(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    movsd 64(%rsp), %xmm6
    mulsd 88(%rsp), %xmm6
    mulsd %xmm2, %xmm6

    movsd 208(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    movsd 392(%rsp), %xmm8
    mulsd %xmm11, %xmm8
    movsd 96(%rsp), %xmm9
    mulsd 72(%rsp), %xmm9
    subsd %xmm9, %xmm8
    divsd %xmm1, %xmm8
    addsd %xmm8, %xmm7

    subsd 304(%rsp), %xmm3
    mulsd %xmm10, %xmm3
    addsd 224(%rsp), %xmm3
    movsd %xmm3, 0(%r15)

    subsd 312(%rsp), %xmm4
    mulsd %xmm10, %xmm4
    addsd 232(%rsp), %xmm4
    movsd %xmm4, 8(%r15)

    subsd 320(%rsp), %xmm5
    mulsd %xmm10, %xmm5
    addsd 240(%rsp), %xmm5
    movsd %xmm5, 16(%r15)

    subsd 328(%rsp), %xmm6
    mulsd %xmm10, %xmm6
    addsd 248(%rsp), %xmm6
    movsd %xmm6, 24(%r15)

    subsd 336(%rsp), %xmm7
    mulsd %xmm10, %xmm7
    addsd 256(%rsp), %xmm7
    movsd %xmm7, 32(%r15)

    jmp .Lface_next

.Lhllc_star_right_real:
    movsd 200(%rsp), %xmm10
    movsd 384(%rsp), %xmm11

    movsd %xmm10, %xmm0
    subsd 128(%rsp), %xmm0
    movsd %xmm10, %xmm1
    subsd %xmm11, %xmm1
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2

    movsd 120(%rsp), %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, %xmm4
    mulsd %xmm11, %xmm4
    movsd 120(%rsp), %xmm5
    mulsd 136(%rsp), %xmm5
    mulsd %xmm2, %xmm5
    movsd 120(%rsp), %xmm6
    mulsd 144(%rsp), %xmm6
    mulsd %xmm2, %xmm6

    movsd 216(%rsp), %xmm7
    mulsd %xmm2, %xmm7
    movsd 392(%rsp), %xmm8
    mulsd %xmm11, %xmm8
    movsd 152(%rsp), %xmm9
    mulsd 128(%rsp), %xmm9
    subsd %xmm9, %xmm8
    divsd %xmm1, %xmm8
    addsd %xmm8, %xmm7

    subsd 344(%rsp), %xmm3
    mulsd %xmm10, %xmm3
    addsd 264(%rsp), %xmm3
    movsd %xmm3, 0(%r15)

    subsd 352(%rsp), %xmm4
    mulsd %xmm10, %xmm4
    addsd 272(%rsp), %xmm4
    movsd %xmm4, 8(%r15)

    subsd 360(%rsp), %xmm5
    mulsd %xmm10, %xmm5
    addsd 280(%rsp), %xmm5
    movsd %xmm5, 16(%r15)

    subsd 368(%rsp), %xmm6
    mulsd %xmm10, %xmm6
    addsd 288(%rsp), %xmm6
    movsd %xmm6, 24(%r15)

    subsd 376(%rsp), %xmm7
    mulsd %xmm10, %xmm7
    addsd 296(%rsp), %xmm7
    movsd %xmm7, 32(%r15)

    jmp .Lface_next

.Lface_next:
    mov 56(%rsp), %rbx
    inc %rbx
    mov %rbx, 56(%rsp)
    jmp .Lface_loop

.Lface_done:
    add $400, %rsp
    pop %r9
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.align 8
.Lhalf: .quad 0x3FE0000000000000
