.section .text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $512, %rsp
    
    mov %rdi, %r12              # n
    mov %rsi, %r13              # q
    mov %rdx, %r14              # shock
    movq %rcx, %r15             # hybrid (fixed: movq instead of mov with %r15w)
    mov %r8, %rbx               # flux
    
    movsd %xmm0, -8(%rbp)       # tiny
    movsd %xmm1, -16(%rbp)      # smalldens
    movsd %xmm2, -24(%rbp)      # smallpres
    movsd %xmm3, -32(%rbp)      # cvisc
    
    # prevp at -72, qm at -128, qp at -184 (7 doubles each)
    xor %rcx, %rcx
.Linit_prevp:
    cmp $7, %rcx
    jge .Linit_prevp_done
    movsd 112(%r13, %rcx, 8), %xmm0
    movsd %xmm0, -72(%rbp, %rcx, 8)
    inc %rcx
    jmp .Linit_prevp
.Linit_prevp_done:
    
    mov $-1, %r10
    
.Lmain_loop:
    cmp %r12, %r10
    jg .Lmain_loop_end
    
    mov %r13, %rdi
    mov %r10, %rsi
    call .Lflattening
    movsd %xmm0, -256(%rbp)
    
    mov %r13, %rdi
    mov %r10, %rsi
    movsd -256(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    lea -128(%rbp), %rcx
    lea -184(%rbp), %rdx
    call .Lreconstruct
    
    cmp $0, %r10
    jl .Lskip_flux
    
    lea -72(%rbp), %rdi
    lea -128(%rbp), %rsi
    
    xor %edx, %edx
    cmpq $0, %r15              # fixed: cmpq instead of cmp with %r15w
    je .Lno_shock_check
    mov (%r14, %r10, 8), %eax
    cmp $0, %eax
    jne .Lset_hll
    mov 8(%r14, %r10, 8), %eax
    cmp $0, %eax
    je .Lno_shock_check
.Lset_hll:
    mov $1, %edx
.Lno_shock_check:
    
    movsd -8(%rbp), %xmm0
    mov %rbx, %r8
    mov %r10, %rax
    imul $40, %rax
    add %rax, %r8
    call .Lriemann
    
    movsd -32(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1
    je .Lskip_viscosity
    
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    lea (%r13, %rax), %r9
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    lea (%r13, %rax), %r11
    
    movsd 8(%r9), %xmm1
    movsd 8(%r11), %xmm2
    subsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    mulsd -32(%rbp), %xmm1
    
    mov %r9, %rdi
    lea -144(%rbp), %rsi
    call .Lcons
    
    mov %r11, %rdi
    lea -104(%rbp), %rsi
    call .Lcons
    
    xor %rcx, %rcx
.Lvisc_loop:
    cmp $5, %rcx
    jge .Lvisc_done
    movsd -144(%rbp, %rcx, 8), %xmm2
    movsd -104(%rbp, %rcx, 8), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8, %rcx, 8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r8, %rcx, 8)
    inc %rcx
    jmp .Lvisc_loop
.Lvisc_done:
.Lskip_viscosity:
.Lskip_flux:
    
    xor %rcx, %rcx
.Lcopy_prevp:
    cmp $7, %rcx
    jge .Lcopy_done
    movsd -184(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, -72(%rbp, %rcx, 8)
    inc %rcx
    jmp .Lcopy_prevp
.Lcopy_done:
    
    inc %r10
    jmp .Lmain_loop
    
.Lmain_loop_end:
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret


.Lflattening:
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    mov %rsi, %rax
    imul $56, %rax
    
    movsd 256(%rdi, %rax), %xmm0
    movsd 112(%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -8(%rbp)
    
    movsd 384(%rdi, %rax), %xmm0
    movsd -56(%rdi, %rax), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, -16(%rbp)
    
    movsd -8(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -8(%rbp)
    
    movsd -16(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -16(%rbp)
    
    movsd -16(%rbp), %xmm0
    movsd .Lflatten_1e99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -24(%rbp)
    
    movsd 200(%rdi, %rax), %xmm0
    movsd 208(%rdi, %rax), %xmm1
    mulsd %xmm1, %xmm0
    movsd -8(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -32(%rbp)
    
    movsd .Lflatten_085(%rip), %xmm0
    movsd -24(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lflatten_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    movsd .Lflatten_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)
    
    movsd .Lflatten_one(%rip), %xmm0
    
    movsd 232(%rdi, %rax), %xmm1
    movsd 168(%rdi, %rax), %xmm2
    comisd %xmm2, %xmm1
    jae .Lflat_no_fz
    
    movsd .Lflatten_075(%rip), %xmm0
    movsd -32(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd .Lflatten_050(%rip), %xmm1
    divsd %xmm1, %xmm0
    
    movsd .Lflatten_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)
    
    movsd -40(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    comisd %xmm1, %xmm0
    ja .Lflat_use_a
    movsd %xmm1, %xmm0
    jmp .Lflat_clamp
.Lflat_use_a:
    movsd -40(%rbp), %xmm0
.Lflat_clamp:
    movsd .Lflatten_one(%rip), %xmm1
    minsd %xmm1, %xmm0
.Lflat_no_fz:
    
    add $64, %rsp
    pop %rbp
    ret


.Lreconstruct:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    mov %rcx, -32(%rbp)
    mov %rdx, -40(%rbp)
    
    xor %r8, %r8
.Lrecon_loop:
    cmp $7, %r8
    jge .Lrecon_loop_end
    
    mov %rsi, %rax
    add $3, %rax
    imul $7, %rax
    add %r8, %rax
    movsd (%rdi, %rax, 8), %xmm3
    
    mov -32(%rbp), %rax
    movsd %xmm3, (%rax, %r8, 8)
    
    mov -40(%rbp), %rax
    movsd %xmm3, (%rax, %r8, 8)
    
    inc %r8
    jmp .Lrecon_loop
.Lrecon_loop_end:
    
    mov -32(%rbp), %rax
    movsd (%rax), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    movsd 32(%rax), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
    mov -40(%rbp), %rax
    movsd (%rax), %xmm0
    movsd -16(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, (%rax)
    
    movsd 32(%rax), %xmm0
    movsd -24(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 32(%rax)
    
    add $256, %rsp
    pop %rbp
    ret


.Lcons:
    push %rbp
    mov %rsp, %rbp
    
    movsd (%rdi), %xmm0
    movsd %xmm0, (%rsi)
    
    movsd 8(%rdi), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, 8(%rsi)
    
    movsd 16(%rdi), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm2, %xmm3
    movsd %xmm3, 16(%rsi)
    
    movsd 24(%rdi), %xmm3
    movsd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, 24(%rsi)
    
    movsd 8(%rdi), %xmm1
    movsd 16(%rdi), %xmm2
    movsd 24(%rdi), %xmm3
    
    movsd %xmm1, %xmm4
    mulsd %xmm4, %xmm4
    
    movsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    
    movsd %xmm3, %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    
    movsd .Lflatten_050(%rip), %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm0, %xmm4
    
    movsd 48(%rdi), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 32(%rsi)
    
    pop %rbp
    ret


.Lphys:
    push %rbp
    mov %rsp, %rbp
    
    movsd 8(%rdi), %xmm0
    
    xor %rcx, %rcx
.Lphys_loop:
    cmp $5, %rcx
    jge .Lphys_after
    movsd (%rsi, %rcx, 8), %xmm1
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rdx, %rcx, 8)
    inc %rcx
    jmp .Lphys_loop
.Lphys_after:
    
    movsd 32(%rdi), %xmm1
    movsd 8(%rdx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%rdx)
    
    movsd 32(%rsi), %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%rdx)
    
    pop %rbp
    ret


.Lriemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %edx, -20(%rbp)
    movsd %xmm0, -28(%rbp)
    mov %r8, -36(%rbp)
    
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rdi), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rsi), %xmm1
    minsd %xmm1, %xmm0
    
    movsd -28(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae .Lriemann_compute
    
    mov -36(%rbp), %rax
    xor %rcx, %rcx
.Lriemann_zero:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd .Lflatten_zero(%rip), %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lriemann_zero
    
.Lriemann_compute:
    movsd 40(%rdi), %xmm0
    movsd 32(%rdi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rdi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -44(%rbp)
    
    movsd 40(%rsi), %xmm0
    movsd 32(%rsi), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%rsi), %xmm1
    divsd %xmm1, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -52(%rbp)
    
    movsd 8(%rdi), %xmm0
    movsd -44(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1
    movsd -52(%rbp), %xmm2
    subsd %xmm2, %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, -60(%rbp)
    
    movsd 8(%rdi), %xmm0
    movsd -44(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd 8(%rsi), %xmm1
    movsd -52(%rbp), %xmm2
    addsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -68(%rbp)
    
    mov -8(%rbp), %rdi
    lea -76(%rbp), %rsi
    call .Lcons
    
    mov -16(%rbp), %rdi
    lea -116(%rbp), %rsi
    call .Lcons
    
    mov -8(%rbp), %rdi
    lea -76(%rbp), %rsi
    lea -156(%rbp), %rdx
    call .Lphys
    
    mov -16(%rbp), %rdi
    lea -116(%rbp), %rsi
    lea -196(%rbp), %rdx
    call .Lphys
    
    cmp $0, -20(%rbp)
    je .Lriemann_hllc
    
    movsd -60(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhll_left
    
    movsd -68(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhll_right
    
    xor %rcx, %rcx
.Lhll_mid_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd -68(%rbp), %xmm0
    movsd -156(%rbp, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd -60(%rbp), %xmm2
    movsd -196(%rbp, %rcx, 8), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -60(%rbp), %xmm2
    movsd -68(%rbp), %xmm3
    movsd -116(%rbp, %rcx, 8), %xmm4
    movsd -76(%rbp, %rcx, 8), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd -68(%rbp), %xmm2
    movsd -60(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    mov -36(%rbp), %rax
    movsd %xmm1, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lhll_mid_loop
    
.Lhll_left:
    mov -36(%rbp), %rax
    xor %rcx, %rcx
.Lhll_left_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd -156(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lhll_left_loop
    
.Lhll_right:
    mov -36(%rbp), %rax
    xor %rcx, %rcx
.Lhll_right_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd -196(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lhll_right_loop
    
.Lriemann_hllc:
    movsd -60(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_check_sr
    mov -36(%rbp), %rax
    xor %rcx, %rcx
.Lhllc_l_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd -156(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lhllc_l_loop
    
.Lhllc_check_sr:
    movsd -68(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_mid
    mov -36(%rbp), %rax
    xor %rcx, %rcx
.Lhllc_r_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd -196(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lhllc_r_loop
    
.Lhllc_mid:
    xor %rcx, %rcx
.Lhllc_mid_loop:
    cmp $5, %rcx
    jge .Lriemann_ret
    movsd -68(%rbp), %xmm0
    movsd -156(%rbp, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd -60(%rbp), %xmm2
    movsd -196(%rbp, %rcx, 8), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd -60(%rbp), %xmm2
    movsd -68(%rbp), %xmm3
    movsd -116(%rbp, %rcx, 8), %xmm4
    movsd -76(%rbp, %rcx, 8), %xmm5
    subsd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    movsd -68(%rbp), %xmm2
    movsd -60(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    mov -36(%rbp), %rax
    movsd %xmm1, (%rax, %rcx, 8)
    inc %rcx
    jmp .Lhllc_mid_loop
    
.Lriemann_ret:
    add $256, %rsp
    pop %rbp
    ret


.section .data
.align 8
.Lflatten_zero:
    .double 0.0
.Lflatten_1e99:
    .double 1.0e-99
.Lflatten_010:
    .double 0.10
.Lflatten_050:
    .double 0.50
.Lflatten_075:
    .double 0.75
.Lflatten_085:
    .double 0.85
.Lflatten_one:
    .double 1.0
