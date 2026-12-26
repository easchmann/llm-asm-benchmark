.data
.align 8
const_1e99: .double 1e-99
const_0_5: .double 0.5
const_0_85: .double 0.85
const_0_10: .double 0.10
const_0_75: .double 0.75
const_0_50: .double 0.50
const_1_0: .double 1.0
const_0_0: .double 0.0

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $320, %rsp

    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    mov %r8, %rbx

    mov $-1, %r8

.loop_main:
    cmp %r12, %r8
    jg .end_main

    mov %r13, %rdi
    mov %r8, %rsi
    lea -120(%rbp), %rdx
    lea -184(%rbp), %rcx
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1

    call .flattening_fn
    movsd %xmm0, -288(%rbp)

    mov %r13, %rdi
    mov %r8, %rsi
    movsd -288(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    lea -120(%rbp), %rcx
    lea -184(%rbp), %rdx

    call .reconstruct_fn

    cmp $0, %r8
    jl .skip_riemann

    mov %r8, %rax
    imul $5, %rax
    lea (%rbx, %rax, 8), %r10

    lea -112(%rbp), %rdi
    lea -120(%rbp), %rsi
    xor %edx, %edx

    cmp $1, %r15
    jne .no_hybrid_check
    mov %r8, %rax
    mov (%r14, %rax, 8), %rcx
    mov (%r14, %rax, 8), %rax
    add (%r14, %r8, 8), %rax
    or %rcx, %rax
    and $1, %rax
    mov %rax, %rdx

.no_hybrid_check:
    movsd -8(%rbp), %xmm0
    mov %r10, %rcx

    call .riemann_fn

    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je .skip_cvisc

    mov %r8, %rax
    sub $1, %rax
    mov $3, %rcx
    add %rax, %rcx
    imul $7, %rcx
    mov %rcx, %r10
    add %r13, %r10

    mov %r8, %rax
    mov $3, %rcx
    add %rax, %rcx
    imul $7, %rcx
    mov %rcx, %rax
    add %r13, %rax

    movsd 8(%r10), %xmm1
    movsd 8(%rax), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd -32(%rbp), %xmm1

    mov %r10, %rdi
    lea -280(%rbp), %rsi
    call .cons_fn

    mov %rax, %rdi
    lea -312(%rbp), %rsi
    call .cons_fn

    xor %ecx, %ecx

.visc_loop:
    cmp $5, %ecx
    jge .skip_cvisc

    lea -280(%rbp), %r10
    lea -312(%rbp), %r11
    mov %ecx, %eax
    shl $3, %eax

    movsd (%r10, %rax), %xmm2
    subsd (%r11, %rax), %xmm2
    mulsd %xmm1, %xmm2

    mov %r8, %rax
    imul $5, %rax
    add %rcx, %rax
    shl $3, %rax

    movsd (%rbx, %rax), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rbx, %rax)

    inc %ecx
    jmp .visc_loop

.skip_cvisc:
.skip_riemann:

    xor %ecx, %ecx

.copy_loop:
    cmp $7, %ecx
    jge .copy_done

    mov %ecx, %eax
    shl $3, %eax
    lea -184(%rbp), %r10
    lea -112(%rbp), %r11

    movsd (%r10, %rax), %xmm0
    movsd %xmm0, (%r11, %rax)

    inc %ecx
    jmp .copy_loop

.copy_done:
    inc %r8
    jmp .loop_main

.end_main:
    add $320, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.flattening_fn:
    push %rbx
    sub $32, %rsp

    mov $3, %r8
    add %rsi, %r8

    mov %rsi, %r9
    add $4, %r9
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm2

    mov %rsi, %r9
    add $2, %r9
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm3

    subsd %xmm3, %xmm2
    movsd %xmm2, -8(%rsp)

    mov %rsi, %r9
    add $5, %r9
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm3

    mov %rsi, %r9
    add $1, %r9
    imul $7, %r9
    add %r13, %r9
    movsd 32(%r9), %xmm4

    subsd %xmm4, %xmm3
    movsd %xmm3, -16(%rsp)

    movsd -8(%rsp), %xmm2
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jae .abs_dp_done
    subsd %xmm2, %xmm3
    movsd %xmm3, %xmm2
.abs_dp_done:
    movsd %xmm2, -8(%rsp)

    movsd -16(%rsp), %xmm2
    xorpd %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jae .abs_dp2_done
    subsd %xmm2, %xmm3
    movsd %xmm3, %xmm2
.abs_dp2_done:
    movsd %xmm2, -16(%rsp)

    movsd -16(%rsp), %xmm2
    movsd const_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd -8(%rsp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -24(%rsp)

    imul $7, %r8
    add %r13, %r8
    movsd 40(%r8), %xmm2
    movsd 32(%r8), %xmm3
    mulsd %xmm3, %xmm2
    movsd -8(%rsp), %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, -32(%rsp)

    movsd const_0_85(%rip), %xmm2
    subsd -24(%rsp), %xmm2
    movsd const_0_10(%rip), %xmm3
    divsd %xmm3, %xmm2
    movsd const_1_0(%rip), %xmm3
    movsd const_0_0(%rip), %xmm4
    minsd %xmm3, %xmm2
    maxsd %xmm4, %xmm2
    movsd %xmm2, -40(%rsp)

    movsd const_1_0(%rip), %xmm2

    mov $4, %r9
    add %rsi, %r9
    imul $7, %r9
    add %r13, %r9
    movsd 8(%r9), %xmm3

    movsd 8(%r8), %xmm4
    ucomisd %xmm4, %xmm3
    jae .skip_f_calc

    movsd const_0_75(%rip), %xmm3
    subsd -32(%rsp), %xmm3
    movsd const_0_50(%rip), %xmm4
    divsd %xmm4, %xmm3
    movsd const_1_0(%rip), %xmm4
    minsd %xmm4, %xmm3

    movsd -40(%rsp), %xmm2
    maxsd %xmm3, %xmm2

.skip_f_calc:
    movsd const_1_0(%rip), %xmm3
    minsd %xmm3, %xmm2
    movsd %xmm2, %xmm0

    add $32, %rsp
    pop %rbx
    ret

.reconstruct_fn:
    push %rbx
    sub $128, %rsp

    movsd %xmm0, -136(%rbp)
    movsd %xmm1, -144(%rbp)
    movsd %xmm2, -152(%rbp)

    xor %r8d, %r8d

.recon_loop:
    cmp $7, %r8d
    jge .recon_done

    mov %rsi, %rax
    sub $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm3

    mov %rsi, %rax
    sub $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm4

    mov %rsi, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm5

    mov %rsi, %rax
    add $1, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm6

    mov %rsi, %rax
    add $2, %rax
    add $3, %rax
    imul $7, %rax
    add %r13, %rax
    movsd (%rax, %r8, 8), %xmm7

    movsd %xmm5, %xmm10
    movsd %xmm5, %xmm11

    movsd -136(%rbp), %xmm12
    movsd const_1_0(%rip), %xmm13
    subsd %xmm12, %xmm13

    mulsd %xmm12, %xmm10
    movsd %xmm5, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm10

    mulsd %xmm12, %xmm11
    movsd %xmm5, %xmm14
    mulsd %xmm13, %xmm14
    addsd %xmm14, %xmm11

    movsd %xmm10, (%rsp, %r8, 8)
    movsd %xmm11, 56(%rsp, %r8, 8)

    inc %r8d
    jmp .recon_loop

.recon_done:
    movsd (%rsp), %xmm0
    comisd -144(%rbp), %xmm0
    jae .qm_dens_ok
    movsd -144(%rbp), %xmm0
    movsd %xmm0, (%rsp)
.qm_dens_ok:

    movsd 32(%rsp), %xmm0
    comisd -152(%rbp), %xmm0
    jae .qm_pres_ok
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 32(%rsp)
.qm_pres_ok:

    movsd 56(%rsp), %xmm0
    comisd -144(%rbp), %xmm0
    jae .qp_dens_ok
    movsd -144(%rbp), %xmm0
    movsd %xmm0, 56(%rsp)
.qp_dens_ok:

    movsd 88(%rsp), %xmm0
    comisd -152(%rbp), %xmm0
    jae .qp_pres_ok
    movsd -152(%rbp), %xmm0
    movsd %xmm0, 88(%rsp)
.qp_pres_ok:

    xor %r8d, %r8d
.copy_recon:
    cmp $7, %r8d
    jge .copy_recon_done
    movsd (%rsp, %r8, 8), %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    movsd 56(%rsp, %r8, 8), %xmm0
    movsd %xmm0, (%rdx, %r8, 8)
    inc %r8d
    jmp .copy_recon

.copy_recon_done:
    add $128, %rsp
    pop %rbx
    ret

.cons_fn:
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)

    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)

    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)

    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)

    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd const_0_5(%rip), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%rsi)

    ret

.riemann_fn:
    push %rbp
    sub $160, %rsp

    movsd (%rdi), %xmm1
    movsd (%rsi), %xmm2
    minsd %xmm2, %xmm1
    movsd 32(%rdi), %xmm2
    minsd %xmm2, %xmm1
    movsd 32(%rsi), %xmm2
    minsd %xmm2, %xmm1

    ucomisd %xmm0, %xmm1
    jae .riemann_compute

    xorpd %xmm0, %xmm0
    xor %r8d, %r8d
.zero_loop:
    cmp $5, %r8d
    jge .riemann_end
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8d
    jmp .zero_loop

.riemann_compute:
    movsd 40(%rdi), %xmm1
    movsd 32(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rdi), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -8(%rsp)

    movsd 40(%rsi), %xmm1
    movsd 32(%rsi), %xmm2
    mulsd %xmm2, %xmm1
    movsd (%rsi), %xmm2
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    movsd %xmm1, -16(%rsp)

    movsd 8(%rdi), %xmm1
    subsd -8(%rsp), %xmm1
    movsd 8(%rsi), %xmm2
    subsd -16(%rsp), %xmm2
    minsd %xmm2, %xmm1
    movsd %xmm1, -24(%rsp)

    movsd 8(%rdi), %xmm1
    addsd -8(%rsp), %xmm1
    movsd 8(%rsi), %xmm2
    addsd -16(%rsp), %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, -32(%rsp)

    lea -64(%rsp), %rax
    mov %rdi, %rsi
    push %rdi
    push %rsi
    push %rcx
    push %rdx
    mov %rax, %rsi
    call .cons_fn
    pop %rdx
    pop %rcx
    pop %rsi
    pop %rdi

    lea -96(%rsp), %rax
    mov %rsi, %rdi
    mov %rax, %rsi
    call .cons_fn

    movsd -24(%rsp), %xmm1
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jae .hll_left

    movsd -32(%rsp), %xmm1
    ucomisd %xmm2, %xmm1
    jb .hll_right

    movsd -32(%rsp), %xmm3
    movsd -24(%rsp), %xmm4
    subsd %xmm4, %xmm3

    xor %r8d, %r8d
.hll_middle_loop:
    cmp $5, %r8d
    jge .riemann_end

    movsd -64(%rsp, %r8, 8), %xmm0
    addsd -96(%rsp, %r8, 8), %xmm0
    movsd const_0_5(%rip), %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rcx, %r8, 8)

    inc %r8d
    jmp .hll_middle_loop

.hll_left:
    xor %r8d, %r8d
.hll_left_loop:
    cmp $5, %r8d
    jge .riemann_end
    movsd -64(%rsp, %r8, 8), %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8d
    jmp .hll_left_loop

.hll_right:
    xor %r8d, %r8d
.hll_right_loop:
    cmp $5, %r8d
    jge .riemann_end
    movsd -96(%rsp, %r8, 8), %xmm0
    movsd %xmm0, (%rcx, %r8, 8)
    inc %r8d
    jmp .hll_right_loop

.riemann_end:
    add $160, %rsp
    pop %rbp
    ret
