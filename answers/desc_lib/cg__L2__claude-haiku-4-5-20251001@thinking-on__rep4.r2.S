.text
.globl cg

cg:
    pushq %rbp
    movq %rsp, %rbp
    subq $96, %rsp
    
    # Local storage (relative to rbp):
    # -8: nx, -16: ny, -24: nz, -32: iters
    # -40: b, -48: x, -56: work
    # -64: grid_size, -72: ny*nz
    # -80: rrr
    # -88: m (main loop counter)
    
    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)
    movq %r8, -40(%rbp)
    movq %r9, -48(%rbp)
    movq 16(%rbp), %r8
    movq %r8, -56(%rbp)
    
    # Calculate grid_size = nx * ny * nz
    movq %rdi, %rax
    imulq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, -64(%rbp)
    
    # Calculate ny*nz
    movq %rsi, %rax
    imulq %rdx, %rax
    movq %rax, -72(%rbp)
    
    # Apply Laplacian to x
    xorq %r11, %r11
    
.apply_lap_x_loop:
    movq -64(%rbp), %r10
    cmpq %r10, %r11
    jge .apply_lap_x_done
    
    movq %r11, %rax
    xorq %rdx, %rdx
    movq -24(%rbp), %rcx
    divq %rcx
    movq %rdx, %r8
    movq %rax, %rcx
    xorq %rdx, %rdx
    movq -16(%rbp), %rsi
    divq %rsi
    movq %rdx, %rdi
    
    movq -48(%rbp), %r9
    movsd (%r9,%r11,8), %xmm0
    movsd %xmm0, %xmm1
    mulsd .const_6(%rip), %xmm1
    
    testq %rax, %rax
    jz .skip_xim1
    movq %r11, %rcx
    subq -72(%rbp), %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xim1:
    
    movq %rax, %rcx
    incq %rcx
    cmpq -8(%rbp), %rcx
    jge .skip_xip1
    movq %r11, %rcx
    addq -72(%rbp), %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xip1:
    
    testq %rdi, %rdi
    jz .skip_xjm1
    movq %r11, %rcx
    subq -24(%rbp), %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xjm1:
    
    movq %rdi, %rcx
    incq %rcx
    cmpq -16(%rbp), %rcx
    jge .skip_xjp1
    movq %r11, %rcx
    addq -24(%rbp), %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xjp1:
    
    testq %r8, %r8
    jz .skip_xkm1
    movq %r11, %rcx
    decq %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xkm1:
    
    movq %r8, %rcx
    incq %rcx
    cmpq -24(%rbp), %rcx
    jge .skip_xkp1
    movq %r11, %rcx
    incq %rcx
    subsd (%r9,%rcx,8), %xmm1
.skip_xkp1:
    
    movq -56(%rbp), %rax
    movq -64(%rbp), %rcx
    leaq (%rax,%rcx,8), %rax
    leaq (%rax,%rcx,8), %rax
    movsd %xmm1, (%rax,%r11,8)
    
    incq %r11
    jmp .apply_lap_x_loop
    
.apply_lap_x_done:
    # Compute r = b - A*x
    movq -40(%rbp), %r11
    movq -56(%rbp), %r10
    movq -64(%rbp), %r8
    movq %r10, %rax
    movq %r8, %rcx
    leaq (%rax,%rcx,8), %rax
    leaq (%rax,%rcx,8), %r9
    
    xorq %r11, %r11
.compute_r_loop:
    cmpq %r8, %r11
    jge .compute_r_done
    movq -40(%rbp), %rax
    movsd (%rax,%r11,8), %xmm0
    subsd (%r9,%r11,8), %xmm0
    movq -56(%rbp), %rax
    movsd %xmm0, (%rax,%r11,8)
    incq %r11
    jmp .compute_r_loop
    
.compute_r_done:
    movq -56(%rbp), %r10
    leaq (%r10,%r8,8), %r11
    xorq %r9, %r9
.copy_p_loop:
    cmpq %r8, %r9
    jge .copy_p_done
    movsd (%r10,%r9,8), %xmm0
    movsd %xmm0, (%r11,%r9,8)
    incq %r9
    jmp .copy_p_loop
    
.copy_p_done:
    xorpd %xmm0, %xmm0
    xorq %r9, %r9
.dot_r_loop:
    cmpq %r8, %r9
    jge .dot_r_done
    movsd (%r10,%r9,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %r9
    jmp .dot_r_loop
    
.dot_r_done:
    movsd %xmm0, -80(%rbp)
    
    movq -32(%rbp), %rcx
    testq %rcx, %rcx
    jz .cg_main_done
    
    movq $0, -88(%rbp)
    
.cg_main_loop:
    movq -88(%rbp), %r11
    movq -32(%rbp), %rcx
    cmpq %rcx, %r11
    jge .cg_main_done
    
    movq -56(%rbp), %r10
    leaq (%r10,%r8,8), %r11
    
    xorq %r9, %r9
    
.apply_lap_p_loop:
    cmpq %r8, %r9
    jge .apply_lap_p_done
    
    movq %r9, %rax
    xorq %rdx, %rdx
    movq -24(%rbp), %rcx
    divq %rcx
    movq %rdx, %rdi
    movq %rax, %rsi
    xorq %rdx, %rdx
    movq -16(%rbp), %rcx
    divq %rcx
    movq %rdx, %rcx
    
    movsd (%r11,%r9,8), %xmm0
    movsd %xmm0, %xmm1
    mulsd .const_6(%rip), %xmm1
    
    testq %rax, %rax
    jz .skip_pim1
    movq %r9, %rdx
    subq -72(%rbp), %rdx
    subsd (%r11,%rdx,8), %xmm1
.skip_pim1:
    movq %rax, %rdx
    incq %rdx
    cmpq -8(%rbp), %rdx
    jge .skip_pip1
    movq %r9, %rdx
    addq -72(%rbp), %rdx
    subsd (%r11,%rdx,8), %xmm1
.skip_pip1:
    testq %rcx, %rcx
    jz .skip_pjm1
    movq %r9, %rdx
    subq -24(%rbp), %rdx
    subsd (%r11,%rdx,8), %xmm1
.skip_pjm1:
    movq %rcx, %rdx
    incq %rdx
    cmpq -16(%rbp), %rdx
    jge .skip_pjp1
    movq %r9, %rdx
    addq -24(%rbp), %rdx
    subsd (%r11,%rdx,8), %xmm1
.skip_pjp1:
    testq %rdi, %rdi
    jz .skip_pkm1
    movq %r9, %rdx
    decq %rdx
    subsd (%r11,%rdx,8), %xmm1
.skip_pkm1:
    movq %rdi, %rdx
    incq %rdx
    cmpq -24(%rbp), %rdx
    jge .skip_pkp1
    movq %r9, %rdx
    incq %rdx
    subsd (%r11,%rdx,8), %xmm1
.skip_pkp1:
    
    movq -56(%rbp), %rax
    movq -64(%rbp), %rdx
    leaq (%rax,%rdx,8), %rax
    leaq (%rax,%rdx,8), %rax
    movsd %xmm1, (%rax,%r9,8)
    
    incq %r9
    jmp .apply_lap_p_loop
    
.apply_lap_p_done:
    movq -56(%rbp), %r10
    leaq (%r10,%r8,8), %r11
    movq %r10, %rax
    leaq (%rax,%r8,8), %rax
    leaq (%rax,%r8,8), %rsi
    
    xorpd %xmm2, %xmm2
    xorq %r9, %r9
.pap_loop:
    cmpq %r8, %r9
    jge .pap_done
    movsd (%r11,%r9,8), %xmm0
    movsd (%rsi,%r9,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm2
    incq %r9
    jmp .pap_loop
    
.pap_done:
    movsd -80(%rbp), %xmm0
    divsd %xmm2, %xmm0
    
    movq -48(%rbp), %rax
    xorq %r9, %r9
.update_x_loop:
    cmpq %r8, %r9
    jge .update_x_done
    movsd (%r11,%r9,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rax,%r9,8), %xmm1
    movsd %xmm1, (%rax,%r9,8)
    incq %r9
    jmp .update_x_loop
    
.update_x_done:
    xorq %r9, %r9
.update_r_loop:
    cmpq %r8, %r9
    jge .update_r_done
    movsd (%rsi,%r9,8), %xmm1
    mulsd %xmm0, %xmm1
    movq -56(%rbp), %rax
    movsd (%rax,%r9,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%rax,%r9,8)
    incq %r9
    jmp .update_r_loop
    
.update_r_done:
    xorpd %xmm3, %xmm3
    xorq %r9, %r9
.rrr_new_loop:
    cmpq %r8, %r9
    jge .rrr_new_done
    movq -56(%rbp), %rax
    movsd (%rax,%r9,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm3
    incq %r9
    jmp .rrr_new_loop
    
.rrr_new_done:
    movsd -80(%rbp), %xmm4
    movsd %xmm3, %xmm5
    divsd %xmm4, %xmm5
    
    xorq %r9, %r9
.update_p_loop:
    cmpq %r8, %r9
    jge .update_p_done
    movsd (%r11,%r9,8), %xmm1
    mulsd %xmm5, %xmm1
    movq -56(%rbp), %rax
    addsd (%rax,%r9,8), %xmm1
    movsd %xmm1, (%r11,%r9,8)
    incq %r9
    jmp .update_p_loop
    
.update_p_done:
    movsd %xmm3, -80(%rbp)
    
    movq -88(%rbp), %r11
    incq %r11
    movq %r11, -88(%rbp)
    jmp .cg_main_loop
    
.cg_main_done:
    movsd -80(%rbp), %xmm0
    
    addq $96, %rsp
    popq %rbp
    ret

.section .rodata
.align 8
.const_6:
    .double 6.0
