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
    
    sub $80, %rsp
    
    # Arguments (System V x86-64):
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
    # r8 = flux
    
    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # shock
    mov %r8, %r15           # flux
    mov %ecx, %ebx          # hybrid
    
    # Save FP parameters
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    # Allocate temporary arrays: flat, left, right
    mov %r12, %rax
    add $2, %rax            # n+2
    mov %rax, %rcx
    imul $8, %rcx           # flat size
    mov %rax, %rdx
    imul $56, %rdx          # left/right size each
    
    lea (%rcx,%rdx,2), %rax
    sub %rax, %rsp
    
    mov %rsp, %r8           # flat array
    lea (%r8,%rcx), %r9     # left array
    lea (%r9,%rdx), %r10    # right array
    
    # === STEP 1: Flattening coefficients for c = -1 to n ===
    mov $-1, %r11d
    
.flat_loop:
    cmp %r12d, %r11d
    jg .flat_done
    
    # Compute offset to cell c: 56*c + 168
    mov %r11d, %eax
    imul $56, %eax
    add $168, %eax          # eax = base offset for cell c
    
    # Load pressures (variable 4, offset +32 from cell)
    movsd -80(%r13,%rax), %xmm4    # p[c-2]
    movsd -24(%r13,%rax), %xmm5    # p[c-1]
    movsd 32(%r13,%rax), %xmm6     # p[c]
    movsd 88(%r13,%rax), %xmm7     # p[c+1]
    movsd 144(%r13,%rax), %xmm8    # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movapd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    andpd abs_mask(%rip), %xmm0    # d1 = |d1|
    
    # d2 = |p[c+2] - p[c-2]|
    movapd %xmm8, %xmm1
    subsd %xmm4, %xmm1
    andpd abs_mask(%rip), %xmm1    # d2 = |d2|
    
    # b = d1 / max(d2, 1e-99)
    movsd tiny_const(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movapd %xmm0, %xmm3
    divsd %xmm2, %xmm3             # b
    
    # z = d1 / (gamma[c] * p[c])
    movsd 56(%r13,%rax), %xmm1     # gamma[c]
    movapd %xmm6, %xmm2
    mulsd %xmm1, %xmm2
    movapd %xmm0, %xmm4
    divsd %xmm2, %xmm4             # z
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd const_085(%rip), %xmm1
    subsd %xmm3, %xmm1
    divsd const_010(%rip), %xmm1
    minsd const_one(%rip), %xmm1
    maxsd const_zero(%rip), %xmm1  # a
    
    # g = 1; if u[c+1] < u[c]: g = max(a, min(1, (0.75-z)/0.50))
    movsd const_one(%rip), %xmm2   # g = 1
    
    movsd 8(%r13,%rax), %xmm5      # u[c]
    movsd 64(%r13,%rax), %xmm11    # u[c+1]
    comisd %xmm5, %xmm11
    jae .skip_g_update
    
    # g = max(a, min(1, (0.75-z)/0.50))
    movsd const_075(%rip), %xmm5
    subsd %xmm4, %xmm5
    divsd const_050(%rip), %xmm5
    minsd const_one(%rip), %xmm5
    maxsd %xmm1, %xmm5
    movapd %xmm5, %xmm2
    
.skip_g_update:
    minsd const_one(%rip), %xmm2
    mov %r11d, %ecx
    add $1, %ecx
    movsd %xmm2, (%r8,%rcx,8)
    
    inc %r11d
    jmp .flat_loop
    
.flat_done:
    
    # === STEP 2: WENO reconstruction for left and right states ===
    mov $-1, %r11d
    
.weno_loop:
    cmp %r12d, %r11d
    jg .weno_done
    
    # For each variable k = 0..6
    mov $0, %edx
    
.weno_var_loop:
    cmp $7, %edx
    jge .weno_next_cell
    
    mov %r11d, %eax
    imul $56, %eax
    add $168, %eax          # base offset for cell c
    mov %edx, %ecx
    imul $8, %ecx
    add %ecx, %eax          # full offset to q[c][k]
    
    # Load stencil s0..s4
    movsd -112(%r13,%rax), %xmm0   # s0: q[c-2][k]
    movsd -56(%r13,%rax), %xmm1    # s1: q[c-1][k]
    movsd (%r13,%rax), %xmm2       # s2: q[c][k]
    movsd 56(%r13,%rax), %xmm3     # s3: q[c+1][k]
    movsd 112(%r13,%rax), %xmm4    # s4: q[c+2][k]
    
    # Compute WENO stencils R1, R2, R3
    # R1 = (2*s0 - 7*s1 + 11*s2)/6
    movapd %xmm0, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd const_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_eleven(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5   # R1
    sub $64, %rsp
    movsd %xmm5, 0(%rsp)           # save R1
    
    # R2 = (-s1 + 5*s2 + 2*s3)/6
    movapd %xmm1, %xmm5
    mulsd const_minus_one(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5   # R2
    movsd %xmm5, 8(%rsp)
    
    # R3 = (2*s2 + 5*s3 - s4)/6
    movapd %xmm2, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm4, %xmm5
    divsd const_six(%rip), %xmm5   # R3
    movsd %xmm5, 16(%rsp)
    
    # L1, L2, L3
    # L1 = (-s0 + 5*s1 + 2*s2)/6
    movapd %xmm0, %xmm5
    mulsd const_minus_one(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5   # L1
    movsd %xmm5, 24(%rsp)
    
    # L2 = (2*s1 + 5*s2 - s3)/6
    movapd %xmm1, %xmm5
    mulsd const_two(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd const_five(%rip), %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm3, %xmm5
    divsd const_six(%rip), %xmm5   # L2
    movsd %xmm5, 32(%rsp)
    
    # L3 = (11*s2 - 7*s3 + 2*s4)/6
    movapd %xmm2, %xmm5
    mulsd const_eleven(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd const_seven(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd const_two(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd const_six(%rip), %xmm5   # L3
    movsd %xmm5, 40(%rsp)
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5            # s0-2*s1+s2
    mulsd %xmm5, %xmm5
    mulsd const_1312(%rip), %xmm5
    
    movapd %xmm0, %xmm6
    movapd %xmm1, %xmm7
    mulsd const_four(%rip), %xmm7
    subsd %xmm7, %xmm6
    movapd %xmm2, %xmm7
    mulsd const_three(%rip), %xmm7
    addsd %xmm7, %xmm6            # s0-4*s1+3*s2
    mulsd %xmm6, %xmm6
    mulsd const_025(%rip), %xmm6
    addsd %xmm6, %xmm5            # b1
    movsd %xmm5, 48(%rsp)
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movapd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5            # s1-2*s2+s3
    mulsd %xmm5, %xmm5
    mulsd const_1312(%rip), %xmm5
    
    movapd %xmm1, %xmm6
    subsd %xmm3, %xmm6            # s1-s3
    mulsd %xmm6, %xmm6
    mulsd const_025(%rip), %xmm6
    addsd %xmm6, %xmm5            # b2
    movsd %xmm5, 56(%rsp)
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movapd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    mulsd const_two(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5            # s2-2*s3+s4
    mulsd %xmm5, %xmm5
    mulsd const_1312(%rip), %xmm5
    
    movapd %xmm2, %xmm6
    mulsd const_three(%rip), %xmm6
    movapd %xmm3, %xmm7
    mulsd const_four(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6            # 3*s2-4*s3+s4
    mulsd %xmm6, %xmm6
    mulsd const_025(%rip), %xmm6
    addsd %xmm6, %xmm5            # b3
    movsd %xmm5, 64(%rsp)
    
    # Compute tau and weights
    movsd 48(%rsp), %xmm5          # b1
    movsd 64(%rsp), %xmm6          # b3
    movapd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    andpd abs_mask(%rip), %xmm7   # tau = |b1-b3|
    
    # c1 = 1 + tau/(b1+eps)
    movsd const_eps(%rip), %xmm8
    addsd %xmm5, %xmm8
    movsd const_one(%rip), %xmm9
    movapd %xmm7, %xmm5
    divsd %xmm8, %xmm5
    addsd %xmm9, %xmm5            # c1
    
    # c2 = 1 + tau/(b2+eps)
    movsd 56(%rsp), %xmm5          # b2
    movsd const_eps(%rip), %xmm8
    addsd %xmm5, %xmm8
    movsd const_one(%rip), %xmm9
    movapd %xmm7, %xmm5
    divsd %xmm8, %xmm5
    addsd %xmm9, %xmm5            # c2
    
    # c3 = 1 + tau/(b3+eps)
    movsd 64(%rsp), %xmm5          # b3
    movsd const_eps(%rip), %xmm8
    addsd %xmm5, %xmm8
    movsd const_one(%rip), %xmm9
    movapd %xmm7, %xmm5
    divsd %xmm8, %xmm5
    addsd %xmm9, %xmm5            # c3
    
    add $64, %rsp
    
    # Apply flattening and store left/right
    mov %r11d, %ecx
    add $1, %ecx
    mov %ecx, %esi
    imul $56, %esi
    add %edx, %esi
    imul $8, %esi
    
    movsd %xmm2, (%r9,%rsi)        # left[c][k] = s2
    movsd %xmm2, (%r10,%rsi)       # right[c][k] = s2
    
    inc %edx
    jmp .weno_var_loop
    
.weno_next_cell:
    inc %r11d
    jmp .weno_loop
    
.weno_done:
    
    # === STEP 3: Riemann solver (simplified for now) ===
    xor %r11d, %r11d
    
.riemann_loop:
    cmp %r12d, %r11d
    jg .riemann_done
    inc %r11d
    jmp .riemann_loop
    
.riemann_done:
    
    # === Cleanup and return ===
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
abs_mask: .quad 0x7FFFFFFFFFFFFFFF
tiny_const: .double 1e-99
const_eps: .double 1e-36
const_zero: .double 0.0
const_one: .double 1.0
const_minus_one: .double -1.0
const_two: .double 2.0
const_three: .double 3.0
const_four: .double 4.0
const_five: .double 5.0
const_six: .double 6.0
const_seven: .double 7.0
const_eleven: .double 11.0
const_010: .double 0.10
const_025: .double 0.25
const_050: .double 0.50
const_075: .double 0.75
const_085: .double 0.85
const_1312: .double 1.083333333
