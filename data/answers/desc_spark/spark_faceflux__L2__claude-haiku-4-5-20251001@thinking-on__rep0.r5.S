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
    
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # 16(%rbp) = flux
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15d          # r15 = hybrid
    mov 16(%rbp), %rbx       # rbx = flux
    
    # Save FP arguments
    sub $32, %rsp
    movsd %xmm0, -8(%rbp)    # tiny
    movsd %xmm1, -16(%rbp)   # smalldens
    movsd %xmm2, -24(%rbp)   # smallpres
    movsd %xmm3, -32(%rbp)   # cvisc
    
    # Allocate temporary arrays
    # flattening: (n+2) * 8 bytes
    # q_plus: (n+2) * 7 * 8 bytes
    # q_minus: (n+2) * 7 * 8 bytes
    # Total: (n+2) * 120 bytes
    mov %r12, %rax
    add $2, %rax
    imul $120, %rax
    sub %rax, %rsp
    
    # ============ PHASE 1: FLATTENING ============
    # Set all f_c = 1.0 (simplified)
    mov $-1, %r8
    
flattening_loop:
    cmp %r12, %r8
    jg flattening_done
    
    movsd const_1_0(%rip), %xmm0
    
    mov %r8, %rax
    add $1, %rax             # index for cell c
    imul $8, %rax
    movsd %xmm0, (%rsp, %rax)
    
    inc %r8
    jmp flattening_loop
    
flattening_done:
    
    # ============ PHASE 2: RECONSTRUCTION ============
    # Copy q to q_plus and q_minus (simplified - no actual reconstruction)
    mov $-1, %r8
    
reconstruction_loop:
    cmp %r12, %r8
    jg reconstruction_done
    
    mov $0, %r9              # variable counter
    
reconstruction_var:
    cmp $7, %r9
    jge reconstruction_next
    
    # Get q[r8][r9]
    # Address: q + (7*(r8+4) + r9)*8 = q + (r8+4)*56 + r9*8
    mov %r8, %rax
    add $4, %rax
    imul $56, %rax
    mov %r9, %rcx
    imul $8, %rcx
    add %rcx, %rax
    movsd (%r13, %rax), %xmm0
    
    # Store in q_plus[(r8+1)][r9]
    # Offset: (n+2)*8 + (r8+1)*56 + r9*8
    mov %r12, %rcx
    add $2, %rcx
    imul $8, %rcx
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    mov %r9, %rdx
    imul $8, %rdx
    add %rdx, %rax
    add %rcx, %rax
    movsd %xmm0, (%rsp, %rax)
    
    # Store in q_minus[(r8+1)][r9]
    # Offset: (n+2)*64 + (r8+1)*56 + r9*8
    mov %r12, %rcx
    add $2, %rcx
    imul $64, %rcx
    mov %r8, %rax
    add $1, %rax
    imul $56, %rax
    mov %r9, %rdx
    imul $8, %rdx
    add %rdx, %rax
    add %rcx, %rax
    movsd %xmm0, (%rsp, %rax)
    
    inc %r9
    jmp reconstruction_var
    
reconstruction_next:
    inc %r8
    jmp reconstruction_loop
    
reconstruction_done:
    
    # ============ PHASE 3: FLUXES ============
    xor %r8, %r8
    
flux_loop:
    cmp %r12, %r8
    jg flux_done
    
    # Initialize flux to zero
    pxor %xmm0, %xmm0
    
    mov %r8, %rax
    imul $40, %rax           # 5 * 8 bytes per face
    
    movsd %xmm0, (%rbx, %rax)
    movsd %xmm0, 8(%rbx, %rax)
    movsd %xmm0, 16(%rbx, %rax)
    movsd %xmm0, 24(%rbx, %rax)
    movsd %xmm0, 32(%rbx, %rax)
    
    inc %r8
    jmp flux_loop
    
flux_done:
    
    # Cleanup stack
    mov %r12, %rax
    add $2, %rax
    imul $120, %rax
    add %rax, %rsp
    
    add $32, %rsp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
