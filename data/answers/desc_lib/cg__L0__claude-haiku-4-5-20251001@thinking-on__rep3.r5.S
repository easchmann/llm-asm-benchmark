.section .rodata
.align 8
const_6: .double 6.0

.section .text
.align 16
.globl cg

cg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $56, %rsp
    
    movq %rdi, %r12           # nx
    movq %rsi, %r13           # ny
    movq %rdx, %r14           # nz
    movq %rcx, %r15           # iters
    
    # Calculate n = nx * ny * nz
    movq %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    
    # Calculate ny*nz
    movq %r13, %rcx
    imulq %r14, %rcx
    
    # Save on stack: [rsp+0]=b, [rsp+8]=x, [rsp+16]=n, [rsp+24]=work, [rsp+32]=ny*nz
    movq %r8, (%rsp)
    movq %r9, 8(%rsp)
    movq %rax, 16(%rsp)
    movq 16(%rbp), %rdx       # work
    movq %rdx, 24(%rsp)
    movq %rcx, 32(%rsp)
    
    # Setup pointers: rbx=r, r10=p, r11=q
    movq %rdx, %rbx
    leaq (%rdx,%rax,8), %r10
    leaq (%r10,%rax,8), %r11
    
    # First apply(x, q)
    xorq %r8, %r8
.Li0:
    cmpq %r12, %r8
    jge .Li0e
    
    xorq %r9, %r9
.Lj0:
    cmpq %r13, %r9
    jge .Lj0e
    
    xorq %rcx, %rcx
.Lk0:
    cmpq %r14, %rcx
    jge .Lk0e
    
    # c = (i*ny + j)*nz + k
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    addq %rcx, %rax
    
    # s = 6 * x[c]
    movq 8(%rsp), %rsi
    movsd (%rsi,%rax,8), %xmm0
    mulsd const_6(%rip), %xmm0
    
    # i > 0 check
    testq %r8, %r8
    jz .Limi0
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    subq 32(%rsp), %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limi0:
    
    # i < nx-1 check
    movq %r12, %rsi
    decq %rsi
    cmpq %rsi, %r8
    jge .Limi1
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    addq 32(%rsp), %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limi1:
    
    # j > 0 check
    testq %r9, %r9
    jz .Limj0
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    subq %r14, %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limj0:
    
    # j < ny-1 check
    movq %r13, %rsi
    decq %rsi
    cmpq %rsi, %r9
    jge .Limj1
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    addq %r14, %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limj1:
    
    # k > 0 check
    testq %rcx, %rcx
    jz .Limk0
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    decq %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limk0:
    
    # k < nz-1 check
    movq %r14, %rsi
    decq %rsi
    cmpq %rsi, %rcx
    jge .Limk1
    movq 8(%rsp), %rsi
    movq %rax, %rdx
    incq %rdx
    movsd (%rsi,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limk1:
    
    movsd %xmm0, (%r11,%rax,8)
    
    incq %rcx
    jmp .Lk0
.Lk0e:
    incq %r9
    jmp .Lj0
.Lj0e:
    incq %r8
    jmp .Li0
.Li0e:
    
    # r = b - q; p = r
    xorq %rax, %rax
.Linit:
    cmpq 16(%rsp), %rax
    jge .Linit_end
    
    movq (%rsp), %rcx
    movsd (%rcx,%rax,8), %xmm0
    movsd (%r11,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    
    movsd %xmm0, (%rbx,%rax,8)
    movsd %xmm0, (%r10,%rax,8)
    
    incq %rax
    jmp .Linit
.Linit_end:
    
    # rr = dot(r, r)
    pxor %xmm0, %xmm0
    xorq %rax, %rax
.Ldotrr:
    cmpq 16(%rsp), %rax
    jge .Ldotrr_end
    movsd (%rbx,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    jmp .Ldotrr
.Ldotrr_end:
    movsd %xmm0, 40(%rsp)
    
    # CG iteration loop
    xorq %rcx, %rcx
.Lcg:
    cmpq %r15, %rcx
    jge .Lcg_end
    
    # apply(p, q)
    xorq %r8, %r8
.Li1:
    cmpq %r12, %r8
    jge .Li1e
    
    xorq %r9, %r9
.Lj1:
    cmpq %r13, %r9
    jge .Lj1e
    
    xorq %rsi, %rsi
.Lk1:
    cmpq %r14, %rsi
    jge .Lk1e
    
    movq %r8, %rax
    imulq %r13, %rax
    addq %r9, %rax
    imulq %r14, %rax
    addq %rsi, %rax
    
    movsd (%r10,%rax,8), %xmm0
    mulsd const_6(%rip), %xmm0
    
    testq %r8, %r8
    jz .Limi0_2
    movq %rax, %rdx
    subq 32(%rsp), %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limi0_2:
    
    movq %r12, %rdx
    decq %rdx
    cmpq %rdx, %r8
    jge .Limi1_2
    movq %rax, %rdx
    addq 32(%rsp), %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limi1_2:
    
    testq %r9, %r9
    jz .Limj0_2
    movq %rax, %rdx
    subq %r14, %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limj0_2:
    
    movq %r13, %rdx
    decq %rdx
    cmpq %rdx, %r9
    jge .Limj1_2
    movq %rax, %rdx
    addq %r14, %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limj1_2:
    
    testq %rsi, %rsi
    jz .Limk0_2
    movq %rax, %rdx
    decq %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limk0_2:
    
    movq %r14, %rdx
    decq %rdx
    cmpq %rdx, %rsi
    jge .Limk1_2
    movq %rax, %rdx
    incq %rdx
    movsd (%r10,%rdx,8), %xmm1
    subsd %xmm1, %xmm0
.Limk1_2:
    
    movsd %xmm0, (%r11,%rax,8)
    
    incq %rsi
    jmp .Lk1
.Lk1e:
    incq %r9
    jmp .Lj1
.Lj1e:
    incq %r8
    jmp .Li1
.Li1e:
    
    # alpha = rr / dot(p, q)
    pxor %xmm1, %xmm1
    xorq %rax, %rax
.Ldotpq:
    cmpq 16(%rsp), %rax
    jge .Ldotpq_end
    movsd (%r10,%rax,8), %xmm2
    movsd (%r11,%rax,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq %rax
    jmp .Ldotpq
.Ldotpq_end:
    
    movsd 40(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 48(%rsp)
    
    # x += alpha*p; r -= alpha*q
    xorq %rax, %rax
.Lupd_xr:
    cmpq 16(%rsp), %rax
    jge .Lupd_xr_end
    
    movsd 48(%rsp), %xmm0
    
    movq 8(%rsp), %rdx
    movsd (%r10,%rax,8), %xmm1
    movsd (%rdx,%rax,8), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rdx,%rax,8)
    
    movsd (%r11,%rax,8), %xmm1
    movsd (%rbx,%rax,8), %xmm2
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, (%rbx,%rax,8)
    
    incq %rax
    jmp .Lupd_xr
.Lupd_xr_end:
    
    # rr_new = dot(r, r)
    pxor %xmm1, %xmm1
    xorq %rax, %rax
.Ldotrr2:
    cmpq 16(%rsp), %rax
    jge .Ldotrr2_end
    movsd (%rbx,%rax,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    incq %rax
    jmp .Ldotrr2
.Ldotrr2_end:
    
    # Save rr_new before division
    movsd %xmm1, %xmm2
    movsd 40(%rsp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)
    movsd %xmm2, 40(%rsp)
    
    # p = r + beta*p
    xorq %rax, %rax
.Lupd_p:
    cmpq 16(%rsp), %rax
    jge .Lupd_p_end
    
    movsd 48(%rsp), %xmm0
    movsd (%r10,%rax,8), %xmm1
    movsd (%rbx,%rax,8), %xmm2
    
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%rax,8)
    
    incq %rax
    jmp .Lupd_p
.Lupd_p_end:
    
    incq %rcx
    jmp .Lcg
.Lcg_end:
    
    movsd 40(%rsp), %xmm0
    
    addq $56, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
