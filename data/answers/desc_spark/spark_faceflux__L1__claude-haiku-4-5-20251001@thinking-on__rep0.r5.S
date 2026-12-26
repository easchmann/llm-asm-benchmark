.section .rodata
.align 8
const_1e99:    .double 1e-99
const_1e36:    .double 1e-36
const_085:     .double 0.85
const_075:     .double 0.75
const_025:     .double 0.25
const_010:     .double 0.10
const_060:     .double 0.60
const_030:     .double 0.30
const_050:     .double 0.50
const_one:     .double 1.0
const_zero:    .double 0.0
const_half:    .double 0.5
const_two:     .double 2.0
const_three:   .double 3.0
const_four:    .double 4.0
const_five:    .double 5.0
const_six:     .double 6.0
const_seven:   .double 7.0
const_eleven:  .double 11.0
const_13_12:   .double 1.08333333333333
const_1_4:     .double 0.25
const_d1:      .double 0.1
const_d2:      .double 0.6
const_d3:      .double 0.3

.text
.globl spark_faceflux
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8192, %rsp
    
    # Save parameters immediately (r8 is critical!)
    mov %r8, %r12                   # r12 = flux (SAVE FIRST!)
    mov %rdi, %r13                  # r13 = n
    mov %rsi, %r14                  # r14 = q
    mov %rdx, %r15                  # r15 = shock
    mov %rcx, %rbx                  # rbx = hybrid
    
    # Save floating point parameters
    movsd %xmm0, -8(%rbp)           # tiny
    movsd %xmm1, -16(%rbp)          # smalldens
    movsd %xmm2, -24(%rbp)          # smallpres
    movsd %xmm3, -32(%rbp)          # cvisc
    
    # Allocate arrays on stack
    mov %rsp, %r8                   # r8 = flat array
    mov %r13, %rax
    add $2, %rax
    imul $8, %rax
    sub %rax, %rsp
    
    mov %rsp, %r9                   # r9 = left array
    mov %r13, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    
    mov %rsp, %r10                  # r10 = right array
    mov %r13, %rax
    add $2, %rax
    imul $56, %rax
    sub %rax, %rsp
    
    # Step 1: Flattening coefficients
    mov $-1, %rcx                   # c = -1
.L_flat_loop:
    cmp %r13, %rcx
    jg .L_flat_done
    
    movsd const_one(%rip), %xmm15   # m = 1.0
    mov $-1, %rsi                   # j_offset
    
.L_flat_j_loop:
    cmp $2, %rsi
    jg .L_flat_j_done
    
    mov %rcx, %rdx
    add %rsi, %rdx                  # j = c + offset
    
    # Load pressures for j-2, j-1, j, j+1, j+2
    mov %rdx, %rax
    sub $2, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r14,%rax), %xmm0      # p[j-2]
    
    mov %rdx, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r14,%rax), %xmm1      # p[j-1]
    
    mov %rdx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r14,%rax), %xmm2      # p[j]
    
    mov %rdx, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r14,%rax), %xmm3      # p[j+1]
    
    mov %rdx, %rax
    add $2, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r14,%rax), %xmm4      # p[j+2]
    
    # d1 = |p[j+1] - p[j-1]|
    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    maxsd %xmm6, %xmm5              # d1
    
    # d2 = |p[j+2] - p[j-2]|
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7
    maxsd %xmm7, %xmm6              # d2
    
    # beta = d1 / max(d2, 1e-99)
    movsd const_1e99(%rip), %xmm7
    maxsd %xmm6, %xmm7
    movsd %xmm5, %xmm6
    divsd %xmm7, %xmm6              # beta
    
    # gamma[j] and z = d1 / (gamma[j] * p[j])
    mov %rdx, %rax
    add $4, %rax
    imul $56, %rax
    movsd 40(%r14,%rax), %xmm7      # gamma[j]
    
    movsd %xmm7, %xmm0
    mulsd %xmm2, %xmm0
    movsd %xmm5, %xmm7
    divsd %xmm0, %xmm7              # z
    
    # g = max(0, min(1, (0.85-beta)/0.10))
    movsd const_085(%rip), %xmm0
    subsd %xmm6, %xmm0
    movsd const_010(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd const_one(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0              # g
    
    # Load u[j-1] and u[j+1] for shock check
    mov %rdx, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r14,%rax), %xmm1       # u[j-1]
    
    mov %rdx, %rax
    add $1, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r14,%rax), %xmm2       # u[j+1]
    
    ucomisd %xmm1, %xmm2
    jae .L_skip_shock
    
    # u[j+1] < u[j-1]
    movsd const_075(%rip), %xmm1
    subsd %xmm7, %xmm1
    movsd const_050(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd const_one(%rip), %xmm2
    minsd %xmm2, %xmm1
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    
.L_skip_shock:
    minsd %xmm0, %xmm15
    
    inc %rsi
    jmp .L_flat_j_loop
    
.L_flat_j_done:
    mov %rcx, %rax
    add $1, %rax
    movsd %xmm15, (%r8,%rax,8)
    
    inc %rcx
    jmp .L_flat_loop
    
.L_flat_done:
    
    # Step 3-4: Riemann solver and fluxes
    xor %rcx, %rcx                  # f = 0
.L_flux_loop:
    cmp %r13, %rcx
    jg .L_flux_done
    
    mov %rcx, %rax
    imul $40, %rax
    add %r12, %rax                  # flux[f] address
    
    # Simple Lax-Friedrichs flux
    # Load cells f-1 and f from q
    mov %rcx, %rbx
    sub $1, %rbx
    add $4, %rbx
    imul $56, %rbx
    
    movsd 0(%r14,%rbx), %xmm0       # rho_{f-1}
    movsd 8(%r14,%rbx), %xmm1       # u_{f-1}
    movsd 16(%r14,%rbx), %xmm2      # v_{f-1}
    movsd 24(%r14,%rbx), %xmm3      # w_{f-1}
    movsd 32(%r14,%rbx), %xmm4      # p_{f-1}
    
    # Flux: F_mass = rho*u
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 0(%rax)
    
    # F_xmom = rho*u*u + p
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    mulsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, 8(%rax)
    
    # F_ymom = rho*u*v
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, 16(%rax)
    
    # F_zmom = rho*u*w
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, 24(%rax)
    
    # F_energy = (E+p)*u where E = 0.5*rho*(u^2+v^2+w^2) + re
    movsd 48(%r14,%rbx), %xmm5      # re
    movsd %xmm1, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    movsd const_half(%rip), %xmm8
    mulsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    addsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, 32(%rax)
    
    inc %rcx
    jmp .L_flux_loop
    
.L_flux_done:
    
    add $8192, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
