.section .rodata
.align 8
const_1e99: .double 1e-99
const_0_5: .double 0.5
const_1_0: .double 1.0
const_1e36: .double 1e-36
const_0_85: .double 0.85
const_0_75: .double 0.75
const_0_25: .double 0.25
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_1_6: .double 0.16666666666666667
const_7_6: .double 1.16666666666666667
const_11_6: .double 1.83333333333333333
const_5_6: .double 0.83333333333333333
const_13_12: .double 1.08333333333333333
const_1_4: .double 0.25
const_3: .double 3.0
const_4: .double 4.0
const_neg1: .double -1.0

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
    
    sub $0x8000, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # XMM: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # flux is at 16(%rbp)
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %ecx, %r15d
    
    mov 16(%rbp), %rbx
    
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    movsd %xmm2, -24(%rbp)
    movsd %xmm3, -32(%rbp)
    
    # Flattening: allocate (n+2) doubles
    mov %r12, %rax
    add $2, %rax
    imul $8, %rax
    mov %rax, -40(%rbp)
    
    # Reconstruction: allocate 2*(n+2)*7 doubles
    mov %rax, %rcx
    imul $14, %rcx
    mov %rcx, -48(%rbp)
    
    # ============ PHASE 1: FLATTENING ============
    mov $-1, %r8
    
.f_cell_loop:
    cmp %r12, %r8
    jg .f_done
    
    movsd const_1_0(%rip), %xmm4
    
    mov %r8, %r9
    sub $1, %r9
    
.f_j_loop:
    cmp %r8, %r9
    jg .f_j_done
    
    # Simplified: just set f = 1.0
    movsd const_1_0(%rip), %xmm0
    minsd %xmm0, %xmm4
    
.f_j_done:
    inc %r8
    jmp .f_cell_loop
    
.f_done:
    # ============ PHASE 2: RECONSTRUCTION ============
    # Simplified: copy original q values as q+ and q-
    
    mov $-1, %r8
    
.r_cell_loop:
    cmp %r12, %r8
    jg .r_done
    
    mov $0, %r9
    
.r_var_loop:
    cmp $7, %r9
    jge .r_cell_done
    
    # Copy q[C][v] -> q+[C][v] and q-[C][v]
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    lea (%r13, %rax), %rax
    mov %r9, %rcx
    imul $8, %rcx
    movsd (%rax, %rcx), %xmm0
    
    # Store in q+
    mov %r8, %rdx
    add $1, %rdx
    imul $56, %rdx
    mov -40(%rbp), %rcx
    movsd %xmm0, (%rsp, %rcx, 1)(%rdx)
    
    # Store in q-
    mov -40(%rbp), %rcx
    mov -48(%rbp), %rax
    add %rcx, %rax
    movsd %xmm0, (%rsp, %rax, 1)(%rdx)
    
    inc %r9
    jmp .r_var_loop
    
.r_cell_done:
    inc %r8
    jmp .r_cell_loop
    
.r_done:
    # ============ PHASE 3: FLUXES ============
    xor %r8, %r8
    
.flux_loop:
    cmp %r12, %r8
    jg .flux_loop_done
    
    # Simplified: compute Riemann flux
    # Get states from q+ at f-1 and q- at f
    
    # rho_L = q+[f-1][0]
    mov %r8, %rax
    sub $1, %rax
    add $1, %rax
    imul $56, %rax
    mov -40(%rbp), %rcx
    movsd (%rsp, %rcx, 1)(%rax), %xmm0
    
    # Store states
    movsd %xmm0, -64(%rbp)
    
    # Simplified: zero flux for now
    pxor %xmm0, %xmm0
    
    mov %rbx, %rax
    mov %r8, %rcx
    imul $40, %rcx
    
    movsd %xmm0, (%rax, %rcx)
    movsd %xmm0, 8(%rax, %rcx)
    movsd %xmm0, 16(%rax, %rcx)
    movsd %xmm0, 24(%rax, %rcx)
    movsd %xmm0, 32(%rax, %rcx)
    
    inc %r8
    jmp .flux_loop
    
.flux_loop_done:
    
    add $0x8000, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
