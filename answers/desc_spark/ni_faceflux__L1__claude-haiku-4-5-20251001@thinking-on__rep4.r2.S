.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $176, %rsp
    
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = q pointer
    movq %rdx, %r14          # r14 = shock pointer
    movl %ecx, %r15d         # r15d = hybrid
    movq %r8, %rbx           # rbx = flux pointer
    
    movsd %xmm0, -8(%rbp)    # save tiny
    movsd %xmm1, -16(%rbp)   # save smalldens
    movsd %xmm2, -24(%rbp)   # save smallpres
    movsd %xmm3, -32(%rbp)   # save cvisc
    
    movq %r12, %rax
    addq $2, %rax            # n+2
    movq %rax, -40(%rbp)     # save n+2
    
    imulq $120, %rax         # (n+2)*120 for arrays
    subq %rax, %rsp
    andq $-16, %rsp
    
    movq %rsp, %r9           # r9 = flat array base
    movq -40(%rbp), %rax
    imulq $8, %rax
    leaq (%r9,%rax), %r10    # r10 = left array base
    imulq $8, %rax
    leaq (%r10,%rax), %r11   # r11 = right array base
    
    # Initialize flattening to 1.0
    movsd const_1_0(%rip), %xmm0
    movq $-1, %rcx
    
init_flat_loop:
    cmpq -40(%rbp), %rcx
    jge flattening_loop_start
    
    movq %rcx, %rax
    addq $3, %rax
    imulq $8, %rax
    movsd %xmm0, (%r9,%rax)
    incq %rcx
    jmp init_flat_loop
    
flattening_loop_start:
    movq $-1, %rcx
    
flattening_loop:
    cmpq -40(%rbp), %rcx
    jge face_loop_start
    
    movq %rcx, %rdi
    addq $3, %rdi
    imulq $56, %rdi
    
    # d1 = |p[c+1] - p[c-1]|
    movsd 32(%r13,%rdi), %xmm4
    movsd -56(%r13,%rdi), %xmm5
    subsd %xmm5, %xmm4
    
    xorps %xmm14, %xmm14
    comisd %xmm14, %xmm4
    jae skip_negate1
    movsd const_minus_1_0(%rip), %xmm14
    mulsd %xmm14, %xmm4
skip_negate1:
    movsd %xmm4, %xmm6
    
    # d2 = |p[c+2] - p[c-2]|
    movsd 64(%r13,%rdi), %xmm4
    movsd -112(%r13,%rdi), %xmm5
    subsd %xmm5, %xmm4
    
    xorps %xmm14, %xmm14
    comisd %xmm14, %xmm4
    jae skip_negate2
    movsd const_minus_1_0(%rip), %xmm14
    mulsd %xmm14, %xmm4
skip_negate2:
    movsd %xmm4, %xmm7
    
    # b = d1 / max(d2, 1e-99)
    movsd %xmm7, %xmm0
    movsd const_1e_minus_99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    divsd %xmm0, %xmm6
    
    # z = d1 / (gamma[c] * p[c])
    movsd 40(%r13,%rdi), %xmm0
    movsd 32(%r13,%rdi), %xmm1
    mulsd %xmm0, %xmm1
    divsd %xmm1, %xmm6
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_0_85(%rip), %xmm1
    subsd %xmm6, %xmm1
    movsd const_0_10(%rip), %xmm0
    divsd %xmm0, %xmm1
    movsd const_1_0(%rip), %xmm0
    minsd %xmm1, %xmm0
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    movsd %xmm0, %xmm8
    
    # Check if u[c+1] < u[c]
    movsd 8(%r13,%rdi), %xmm1
    movsd -48(%r13,%rdi), %xmm2
    movsd const_1_0(%rip), %xmm3
    comisd %xmm2, %xmm1
    jae skip_shock
    
    movsd const_0_75(%rip), %xmm1
    subsd %xmm6, %xmm1
    movsd const_0_50(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd const_1_0(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm8, %xmm1
    movsd %xmm1, %xmm3
    
skip_shock:
    # flat[c] = min(1, g)
    movsd const_1_0(%rip), %xmm1
    minsd %xmm1, %xmm3
    
    movq %rcx, %rax
    addq $3, %rax
    imulq $8, %rax
    movsd %xmm3, (%r9,%rax)
    
    incq %rcx
    jmp flattening_loop
    
face_loop_start:
    # Zero out flux array
    movq %rbx, %rax
    xorps %xmm0, %xmm0
    movq %r12, %rcx
    incq %rcx
    imulq $40, %rcx
    xorq %rdx, %rdx
    
zero_flux_loop:
    cmpq %rcx, %rdx
    jge zero_flux_done
    movsd %xmm0, (%rax,%rdx)
    addq $8, %rdx
    jmp zero_flux_loop
    
zero_flux_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
const_1e_minus_99:
    .quad 0x3c1b900000000000
const_0_85:
    .quad 0x3fab333333333333
const_0_10:
    .quad 0x3f599999a0000000
const_0_75:
    .quad 0x3fe8000000000000
const_0_50:
    .quad 0x3fe0000000000000
const_1_0:
    .quad 0x3ff0000000000000
const_minus_1_0:
    .quad 0xbff0000000000000
