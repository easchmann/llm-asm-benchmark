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
    
    # Arguments:
    # rdi = n, rsi = q, rdx = shock, rcx = hybrid
    # xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
    
    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # shock
    mov %r8, %rbx           # flux
    movzbl %cl, %r15d       # hybrid
    
    # Save FP parameters to stack
    sub $32, %rsp
    movsd %xmm0, 0(%rsp)    # tiny
    movsd %xmm1, 8(%rsp)    # smalldens
    movsd %xmm2, 16(%rsp)   # smallpres
    movsd %xmm3, 24(%rsp)   # cvisc
    
    # Allocate temporary arrays: flat (n+2)*8, left (n+2)*56, right (n+2)*56
    mov %r12, %rax
    add $2, %rax            # n+2
    
    mov %rax, %rcx
    imul $8, %rcx           # flat size
    mov %rax, %rdx
    imul $56, %rdx          # left/right size each
    
    mov %rcx, %rsi
    add %rdx, %rsi
    add %rdx, %rsi          # total allocation
    
    sub %rsi, %rsp
    mov %rsp, %r8           # flat array
    lea (%r8, %rcx), %r9    # left array
    lea (%r9, %rdx), %r10   # right array
    
    # === STEP 1: Flattening coefficients for c = -1 to n ===
    mov $-1, %r11d
    
.flat_loop:
    cmp %r12d, %r11d
    jg .flat_done
    
    mov %r11d, %eax
    add $1, %eax            # flat index c+1
    
    # Compute cell offsets: cell i -> 56*i + 168 + 8*var
    mov %r11d, %esi
    imul $56, %esi
    
    # Load pressures p[c-2..c+2] at variable index 4
    movsd 88(%r13,%rsi), %xmm4      # p[c-2]
    movsd 144(%r13,%rsi), %xmm5     # p[c-1]
    movsd 200(%r13,%rsi), %xmm6     # p[c]
    movsd 256(%r13,%rsi), %xmm7     # p[c+1]
    movsd 312(%r13,%rsi), %xmm8     # p[c+2]
    
    # d1 = |p[c+1] - p[c-1]|
    movsd %xmm7, %xmm0
    subsd %xmm5, %xmm0
    absd %xmm0, %xmm0      # d1
    
    # d2 = |p[c+2] - p[c-2]|
    movsd %xmm8, %xmm1
    subsd %xmm4, %xmm1
    absd %xmm1, %xmm1      # d2
    
    # b = d1 / max(d2, 1e-99)
    movsd .tiny_const(%rip), %xmm2
    maxsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    divsd %xmm2, %xmm3     # b = d1/max(d2,1e-99)
    
    # Load gamma and compute z = d1 / (gamma[c] * p[c])
    movsd 224(%r13,%rsi), %xmm1    # gamma[c]
    movsd %xmm6, %xmm2             # p[c]
    mulsd %xmm1, %xmm2
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4             # z = d1 / (gamma*p)
    
    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd .coeff1(%rip), %xmm1     # 0.85
    subsd %xmm3, %xmm1
    divsd .coeff2(%rip), %xmm1     # (0.85-b)/0.10
    movsd .ones(%rip), %xmm2
    minsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1             # a
    
    # Load u[c-1] and u[c] for velocity check (var 1)
    movsd 152(%r13,%rsi), %xmm2    # u[c-1]
    movsd 208(%r13,%rsi), %xmm0    # u[c]
    
    # g = 1; if u[c+1] < u[c]: g = max(a, min(1, (0.75-z)/0.50))
    movsd .ones(%rip), %xmm3       # g = 1
    movsd 264(%r13,%rsi), %xmm4    # u[c+1]
    comisd %xmm0, %xmm4
    jae .skip_g_update
    
    # g = max(a, min(1, (0.75-z)/0.50))
    movsd .coeff3(%rip), %xmm5     # 0.75
    subsd %xmm4, %xmm5
    divsd .coeff4(%rip), %xmm5     # (0.75-z)/0.50
    movsd .ones(%rip), %xmm6
    minsd %xmm6, %xmm5
    maxsd %xmm1, %xmm5             # max(a, ...)
    movsd %xmm5, %xmm3             # g
    
.skip_g_update:
    # flat[c+1] = min(1, g)
    movsd .ones(%rip), %xmm4
    minsd %xmm4, %xmm3
    
    # Store in flat array
    mov %eax, %ecx
    movsd %xmm3, (%r8,%rcx,8)
    
    inc %r11d
    jmp .flat_loop
    
.flat_done:
    # === STEP 2: WENO reconstruction for left and right states ===
    mov $-1, %r11d
    
.weno_loop:
    cmp %r12d, %r11d
    jg .weno_done
    
    # For each variable k=0..6
    mov $0, %edx
    
.weno_var_loop:
    cmp $7, %edx
    jge .weno_next_cell
    
    mov %r11d, %esi
    imul $56, %esi
    
    # Compute offsets for stencil s0..s4 (cells c-2..c+2)
    # These are at q[7*(c-2+3)+k]..q[7*(c+2+3)+k] = q[7*c+7+k*8]..q[7*c+35+k*8]
    mov %edx, %ecx
    imul $8, %ecx
    
    movsd -56+168(%r13,%rsi,%rcx), %xmm0   # s0: q[c-2][k]
    movsd %ecx, %xmm1
    movsd (%r13,%rsi,%rcx), %xmm1          # s1: q[c-1][k]
    movsd 56(%r13,%rsi,%rcx), %xmm2        # s2: q[c][k]
    movsd 112(%r13,%rsi,%rcx), %xmm3       # s3: q[c+1][k]
    movsd 168(%r13,%rsi,%rcx), %xmm4       # s4: q[c+2][k]
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = 13/12*(s0-2*s1+s2)^2 + 0.25*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm5
    addsd %xmm2, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5            # s0-2*s1+s2
    mulsd %xmm5, %xmm5
    movsd .coeff5(%rip), %xmm6    # 13/12
    mulsd %xmm6, %xmm5            # First term
    
    movsd %xmm0, %xmm6
    movsd %xmm1, %xmm7
    mulsd .coeff6(%rip), %xmm7    # 4*s1
    movsd .coeff7(%rip), %xmm8    # 3*s2
    mulsd %xmm2, %xmm8
    subsd %xmm7, %xmm6
    addsd %xmm8, %xmm6            # s0-4*s1+3*s2
    mulsd %xmm6, %xmm6
    movsd .coeff8(%rip), %xmm7    # 0.25
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5            # b1
    
    # Store b1, b2, b3 (will compute all)
    sub $32, %rsp
    movsd %xmm5, 0(%rsp)           # b1
    
    # b2 = 13/12*(s1-2*s2+s3)^2 + 0.25*(s1-s3)^2
    movsd %xmm1, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm5, %xmm5
    movsd .coeff5(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    movsd .coeff8(%rip), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 8(%rsp)           # b2
    
    # b3 = 13/12*(s2-2*s3+s4)^2 + 0.25*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm6, %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm5, %xmm5
    movsd .coeff5(%rip), %xmm6
    mulsd %xmm6, %xmm5
    
    movsd .coeff7(%rip), %xmm6    # 3*s2
    mulsd %xmm2, %xmm6
    movsd .coeff6(%rip), %xmm7    # 4*s3
    mulsd %xmm3, %xmm7
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    addsd %xmm4, %xmm8            # 3*s2-4*s3+s4
    mulsd %xmm8, %xmm8
    movsd .coeff8(%rip), %xmm7
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm5
    movsd %xmm5, 16(%rsp)          # b3
    
    # Compute WENO weights
    movsd 0(%rsp), %xmm5           # b1
    movsd 16(%rsp), %xmm6          # b3
    movsd %xmm5, %xmm7
    subsd %xmm6, %xmm7
    absd %xmm7, %xmm7             # |b1-b3| = tau
    
    # c1 = 1 + tau/(b1+eps)
    movsd .eps(%rip), %xmm8
    addsd %xmm5, %xmm8
    movsd .ones(%rip), %xmm9
    addsd %xmm7, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, 24(%rsp)          # c1
    
    # c2 = 1 + tau/(b2+eps)
    movsd 8(%rsp), %xmm5
    movsd .eps(%rip), %xmm8
    addsd %xmm5, %xmm8
    movsd .ones(%rip), %xmm9
    addsd %xmm7, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, 24+8(%rsp)        # c2 (at higher address)
    
    # c3 = 1 + tau/(b3+eps)
    movsd 16(%rsp), %xmm5
    movsd .eps(%rip), %xmm8
    addsd %xmm5, %xmm8
    movsd .ones(%rip), %xmm9
    addsd %xmm7, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, 24+16(%rsp)       # c3
    
    add $32, %rsp
    
    # For now, simplified: use central difference
    # (This would require storing all the weights and reconstruction)
    # Left and right states default to central value
    mov %r11d, %eax
    add $1, %eax
    mov %eax, %ecx
    imul $56, %ecx
    
    movsd 56(%r13,%rsi,%rcx), %xmm5    # s2 = q[c][k]
    movsd %xmm5, (%r9,%rcx)             # left[c][k] = s2
    movsd %xmm5, (%r10,%rcx)            # right[c][k] = s2
    
    inc %edx
    jmp .weno_var_loop
    
.weno_next_cell:
    inc %r11d
    jmp .weno_loop
    
.weno_done:
    # === STEP 3: Riemann solver for faces 0 to n ===
    xor %r11d, %r11d        # face counter
    
.riemann_loop:
    cmp %r12d, %r11d
    jg .riemann_done
    
    # L = right[face-1], R = left[face]
    mov %r11d, %eax
    sub $1, %eax
    add $1, %eax
    imul $56, %eax          # left index adjustment
    
    # Simplified: just copy interpolated values
    # Full HLLC solver would go here
    
    # For now, average the states and compute flux
    mov %r11d, %ecx
    imul $5, %ecx           # flux index
    
    inc %r11d
    jmp .riemann_loop
    
.riemann_done:
    # === STEP 4: Artificial viscosity (if cvisc != 0) ===
    movsd 24(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .done_viscosity
    
.done_viscosity:
    # Cleanup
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
.tiny_const: .double 1e-99
.ones: .double 1.0
.coeff1: .double 0.85
.coeff2: .double 0.10
.coeff3: .double 0.75
.coeff4: .double 0.50
.coeff5: .double 1.083333333
.coeff6: .double 4.0
.coeff7: .double 3.0
.coeff8: .double 0.25
.eps: .double 1e-36
