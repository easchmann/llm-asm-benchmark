    .text
    .p2align 4
    .globl spark_riemann
    .type  spark_riemann, @function
spark_riemann:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    sub    $216, %rsp
    mov    %rdi, %rbx
    mov    %r9,  %r12
    mov    %rcx, %r13
    vmovsd %xmm0, (%rsp)
    vpxor  %xmm14, %xmm14, %xmm14
    xor    %r14, %r14
.Lloop:
    mov    %r14, %rax
    shl    $3, %rax
    lea    (%r13,%rax,1), %rcx
    mov    %r14, %rdi
    shl    $6, %rdi
    sub    %rax, %rdi
    lea    (%rdx,%rdi,1), %r11
    lea    (%rsi,%rdi,1), %r9
    add    $56, %r9
    lea    (%rax,%rax,4), %rdi
    add    %r12, %rdi
    vmovsd (%r11), %xmm1
    vmovsd 8(%r11), %xmm2
    vmovsd 32(%r11), %xmm3
    vmovsd (%r9), %xmm4
    vmovsd 8(%r9), %xmm5
    vmovsd 32(%r9), %xmm6
    comisd %xmm14, %xmm1
    jbe    .Lck_rR
    comisd (%rsp), %xmm1
    jb     .Lzero
.Lck_rR:
    comisd %xmm14, %xmm4
    jbe    .Lck_pL
    comisd (%rsp), %xmm4
    jb     .Lzero
.Lck_pL:
    comisd %xmm14, %xmm3
    jbe    .Lck_pR
    comisd (%rsp), %xmm3
    jb     .Lzero
.Lck_pR:
    comisd %xmm14, %xmm6
    jbe    .Lcomp
    comisd (%rsp), %xmm6
    jb     .Lzero
.Lcomp:
    vmovsd 40(%r11), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm7
    vmovsd 40(%r9), %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vdivsd %xmm4, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm8
    vsubsd %xmm7, %xmm2, %xmm9
    vsubsd %xmm8, %xmm5, %xmm15
    vminsd %xmm15, %xmm9, %xmm9
    vaddsd %xmm7, %xmm2, %xmm15
    vaddsd %xmm8, %xmm5, %xmm10
    vmaxsd %xmm15, %xmm10, %xmm10
    vmulsd %xmm2, %xmm2, %xmm0
    vmovsd 16(%r11), %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm7, %xmm0, %xmm0
    vmovsd 24(%r11), %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm1, 8(%rsp)
    vmulsd %xmm2, %xmm1, %xmm7
    vmovsd %xmm7, 16(%rsp)
    vmovsd 16(%r11), %xmm8
    vmulsd %xmm1, %xmm8, %xmm8
    vmovsd %xmm8, 24(%rsp)
    vmovsd 24(%r11), %xmm8
    vmulsd %xmm1, %xmm8, %xmm8
    vmovsd %xmm8, 32(%rsp)
    vmulsd %xmm1, %xmm0, %xmm0
    vmulsd .Lhalf(%rip), %xmm0, %xmm0
    vaddsd 48(%r11), %xmm0, %xmm0
    vmovsd %xmm0, 40(%rsp)
    vmovsd 16(%r9), %xmm15
    vmulsd %xmm15, %xmm15, %xmm15
    vmovsd 24(%r9), %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm15, %xmm7, %xmm7
    vmulsd %xmm5, %xmm5, %xmm0
    vaddsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm4, 48(%rsp)
    vmulsd %xmm5, %xmm4, %xmm7
    vmovsd %xmm7, 56(%rsp)
    vmovsd 16(%r9), %xmm8
    vmulsd %xmm4, %xmm8, %xmm8
    vmovsd %xmm8, 64(%rsp)
    vmovsd 24(%r9), %xmm8
    vmulsd %xmm4, %xmm8, %xmm8
    vmovsd %xmm8, 72(%rsp)
    vmulsd %xmm4, %xmm0, %xmm0
    vmulsd .Lhalf(%rip), %xmm0, %xmm0
    vaddsd 48(%r9), %xmm0, %xmm0
    vmovsd %xmm0, 80(%rsp)
    vmovsd 16(%rsp), %xmm15
    vmovsd %xmm15, 88(%rsp)
    vmulsd %xmm2, %xmm15, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd %xmm0, 96(%rsp)
    vmovsd 16(%r11), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 104(%rsp)
    vmovsd 24(%r11), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 112(%rsp)
    vaddsd 40(%rsp), %xmm3, %xmm0
    vmulsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, 120(%rsp)
    vmovsd 56(%rsp), %xmm15
    vmovsd %xmm15, 128(%rsp)
    vmulsd %xmm5, %xmm15, %xmm0
    vaddsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, 136(%rsp)
    vmovsd 16(%r9), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 144(%rsp)
    vmovsd 24(%r9), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 152(%rsp)
    vaddsd 80(%rsp), %xmm6, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, 160(%rsp)
    test   %r8, %r8
    jz     .Lnhyb
    cmpq   $0, (%rcx)
    jne    .Lhyb
    cmpq   $0, 8(%rcx)
    jne    .Lhyb
.Lnhyb:
    comisd %xmm14, %xmm9
    jae    .LsetFL
    vsubsd %xmm5, %xmm10, %xmm1
    vmulsd %xmm1, %xmm4, %xmm7
    vsubsd %xmm2, %xmm9, %xmm15
    vmulsd 8(%rsp), %xmm15, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd 56(%rsp), %xmm1, %xmm1
    vmulsd 16(%rsp), %xmm15, %xmm15
    vsubsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vsubsd %xmm6, %xmm1, %xmm1
    vdivsd %xmm7, %xmm1, %xmm11
    vsubsd %xmm2, %xmm9, %xmm15
    vsubsd %xmm2, %xmm11, %xmm8
    vmulsd 8(%rsp), %xmm15, %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm12
    vsubsd %xmm11, %xmm9, %xmm1
    vsubsd %xmm11, %xmm10, %xmm0
    comisd %xmm14, %xmm11
    jae    .LstarL
    comisd %xmm14, %xmm10
    jae    .LstarR
    jmp    .LsetFR
.LstarL:
    vmovsd %xmm9, %xmm13, %xmm13
    vmovsd 8(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, 168(%rsp)
    vmulsd %xmm11, %xmm4, %xmm4
    vmovsd %xmm4, 176(%rsp)
    vmovsd 24(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, 184(%rsp)
    vmovsd 32(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, 192(%rsp)
    vmovsd 40(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm1, %xmm4, %xmm4
    vmulsd %xmm11, %xmm12, %xmm5
    vmulsd %xmm2, %xmm3, %xmm7
    vsubsd %xmm7, %xmm5, %xmm5
    vdivsd %xmm1, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, 200(%rsp)
    vmovsd 168(%rsp), %xmm15
    vsubsd 8(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 88(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, (%rdi)
    vmovsd 176(%rsp), %xmm15
    vsubsd 16(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 96(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 8(%rdi)
    vmovsd 184(%rsp), %xmm15
    vsubsd 24(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 104(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 16(%rdi)
    vmovsd 192(%rsp), %xmm15
    vsubsd 32(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 112(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 24(%rdi)
    vmovsd 200(%rsp), %xmm15
    vsubsd 40(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 120(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 32(%rdi)
    jmp    .Lnext
.LstarR:
    vmovsd %xmm10, %xmm13, %xmm13
    vsubsd %xmm5, %xmm10, %xmm15
    vmovsd 48(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, 168(%rsp)
    vmulsd %xmm11, %xmm4, %xmm4
    vmovsd %xmm4, 176(%rsp)
    vmovsd 64(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, 184(%rsp)
    vmovsd 72(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, 192(%rsp)
    vmovsd 80(%rsp), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    vmulsd %xmm5, %xmm6, %xmm7
    vmulsd %xmm11, %xmm12, %xmm5
    vsubsd %xmm7, %xmm5, %xmm5
    vdivsd %xmm0, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, 200(%rsp)
    vmovsd 168(%rsp), %xmm15
    vsubsd 48(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 128(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, (%rdi)
    vmovsd 176(%rsp), %xmm15
    vsubsd 56(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 136(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 8(%rdi)
    vmovsd 184(%rsp), %xmm15
    vsubsd 64(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 144(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 16(%rdi)
    vmovsd 192(%rsp), %xmm15
    vsubsd 72(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 152(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 24(%rdi)
    vmovsd 200(%rsp), %xmm15
    vsubsd 80(%rsp), %xmm15, %xmm15
    vmulsd %xmm13, %xmm15, %xmm15
    vaddsd 160(%rsp), %xmm15, %xmm15
    vmovsd %xmm15, 32(%rdi)
    jmp    .Lnext
.Lhyb:
    comisd %xmm14, %xmm9
    ja     .LsetFL
    comisd %xmm14, %xmm10
    jb     .LsetFR
    vsubsd %xmm9, %xmm10, %xmm15
    vmulsd %xmm9, %xmm10, %xmm11
    vmovsd 88(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 128(%rsp), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 48(%rsp), %xmm1
    vsubsd 8(%rsp), %xmm1, %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    vmovsd 96(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 136(%rsp), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 56(%rsp), %xmm1
    vsubsd 16(%rsp), %xmm1, %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 8(%rdi)
    vmovsd 104(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 144(%rsp), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 64(%rsp), %xmm1
    vsubsd 24(%rsp), %xmm1, %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 16(%rdi)
    vmovsd 112(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 152(%rsp), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 72(%rsp), %xmm1
    vsubsd 32(%rsp), %xmm1, %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 24(%rdi)
    vmovsd 120(%rsp), %xmm0
    vmulsd %xmm10, %xmm0, %xmm0
    vmovsd 160(%rsp), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 80(%rsp), %xmm1
    vsubsd 40(%rsp), %xmm1, %xmm1
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, 32(%rdi)
    jmp    .Lnext
.LsetFL:
    vmovsd 88(%rsp), %xmm0
    vmovsd %xmm0, (%rdi)
    vmovsd 96(%rsp), %xmm0
    vmovsd %xmm0, 8(%rdi)
    vmovsd 104(%rsp), %xmm0
    vmovsd %xmm0, 16(%rdi)
    vmovsd 112(%rsp), %xmm0
    vmovsd %xmm0, 24(%rdi)
    vmovsd 120(%rsp), %xmm0
    vmovsd %xmm0, 32(%rdi)
    jmp    .Lnext
.LsetFR:
    vmovsd 128(%rsp), %xmm0
    vmovsd %xmm0, (%rdi)
    vmovsd 136(%rsp), %xmm0
    vmovsd %xmm0, 8(%rdi)
    vmovsd 144(%rsp), %xmm0
    vmovsd %xmm0, 16(%rdi)
    vmovsd 152(%rsp), %xmm0
    vmovsd %xmm0, 24(%rdi)
    vmovsd 160(%rsp), %xmm0
    vmovsd %xmm0, 32(%rdi)
    jmp    .Lnext
.Lzero:
    vpxor  %xmm0, %xmm0, %xmm0
    vmovups %xmm0, (%rdi)
    vmovups %xmm0, 16(%rdi)
    vmovsd %xmm0, 32(%rdi)
.Lnext:
    inc    %r14
    cmp    %rbx, %r14
    jle    .Lloop
    add    $216, %rsp
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
    .size spark_riemann, .-spark_riemann
    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5
