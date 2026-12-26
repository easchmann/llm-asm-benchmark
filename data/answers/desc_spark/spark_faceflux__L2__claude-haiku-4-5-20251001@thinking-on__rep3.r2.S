.section .rodata
.align 8
const_one: .double 1.0
const_zero: .double 0.0
const_half: .double 0.5
const_1_3: .double 0.33333333333333333
const_neg_7_6: .double -1.16666666666666667
const_11_6: .double 1.83333333333333333
const_neg_1_6: .double -0.16666666666666667
const_5_6: .double 0.83333333333333333
const_13_12: .double 1.08333333333333333
const_1_4: .double 0.25
const_1e36: .double 1.0e-36
const_1e99: .double 1.0e-99
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_085: .double 0.85
const_075: .double 0.75
const_four: .double 4.0
const_three: .double 3.0
const_two: .double 2.0

.section .text
.globl spark_faceflux

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    sub $2048, %rsp
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
    # 9th arg (flux) at [rbp+16]
    
    mov %rdi, %r14              # r14 = n
    mov %rsi, %r13              # r13 = q pointer
    mov %rdx, %r12              # r12 = shock pointer
    mov %rcx, %r15w             # r15w = hybrid
    mov 16(%rbp), %r11          # r11 = flux pointer
    
    # Save floating-point arguments in local stack area
    movsd %xmm0, (%rsp)         # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    mov %rsp, %rbx              # rbx = local storage base
    
    # === PHASE 1: FLATTENING ===
    # For each cell C from -1 to n, compute flattening factor f_C
    mov $-1, %r10d              # r10d = C
    
.flatten_loop:
    cmp %r14d, %r10d
    jg .flatten_done
    
    # Set f_C = 1.0 (no flattening for now)
    mov %r10d, %eax
    add $1, %eax                # index = C + 1
    shl $3, %eax                # eax = (C+1) * 8
    movsd const_one(%rip), %xmm0
    movsd %xmm0, 32(%rbx,%rax)  # f[C+1] at offset 32 in local storage
    
    inc %r10d
    jmp .flatten_loop
    
.flatten_done:
    
    # === PHASE 2: RECONSTRUCTION ===
    # For each cell C, reconstruct q+_C and q-_C
    mov $-1, %r10d              # r10d = C
    
.recon_loop:
    cmp %r14d, %r10d
    jg .recon_done
    
    # Get pointer to cell C (offset by 4 for guard cells)
    mov %r10d, %eax
    add $4, %eax                # cell index with guard offset
    imul $56, %eax              # eax = (C+4) * 56
    lea (%r13,%rax), %rsi       # rsi = base address of cell C in q array
    
    # For each variable v = 0..6
    xor %r9d, %r9d              # r9d = v
    
.recon_var_loop:
    cmp $7, %r9d
    jge .recon_next_cell
    
    # Offset for variable v within each cell
    mov %r9d, %edx
    shl $3, %edx                # edx = v * 8
    
    # Load stencil: q_{C-2}, q_{C-1}, q_C, q_{C+1}, q_{C+2}
    mov %rsi, %rax
    sub $112, %rax              # address of C-2
    movsd (%rax,%rdx), %xmm0    # q_{C-2}
    
    mov %rsi, %rax
    sub $56, %rax               # address of C-1
    movsd (%rax,%rdx), %xmm1    # q_{C-1}
    
    movsd (%rsi,%rdx), %xmm2    # q_C
    
    mov %rsi, %rax
    add $56, %rax               # address of C+1
    movsd (%rax,%rdx), %xmm3    # q_{C+1}
    
    mov %rsi, %rax
    add $112, %rax              # address of C+2
    movsd (%rax,%rdx), %xmm4    # q_{C+2}
    
    # Compute right-biased polynomial: P1
    # P1 = (1/3)*q_{C-2} - (7/6)*q_{C-1} + (11/6)*q_C
    movsd const_1_3(%rip), %xmm5
    movsd %xmm0, %xmm6
    mulsd %xmm5, %xmm6          # (1/3)*q_{C-2}
    
    movsd const_neg_7_6(%rip), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7          # -(7/6)*q_{C-1}
    addsd %xmm7, %xmm6
    
    movsd const_11_6(%rip), %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7          # (11/6)*q_C
    addsd %xmm7, %xmm6          # xmm6 = P1
    
    # Compute P2 = -(1/6)*q_{C-1} + (5/6)*q_C + (1/3)*q_{C+1}
    movsd const_neg_1_6(%rip), %xmm5
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    
    movsd const_5_6(%rip), %xmm5
    movsd %xmm2, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7
    
    movsd const_1_3(%rip), %xmm5
    movsd %xmm3, %xmm8
    mulsd %xmm5, %xmm8
    addsd %xmm8, %xmm7          # xmm7 = P2
    
    # Compute P3 = (1/3)*q_C + (5/6)*q_{C+1} - (1/6)*q_{C+2}
    movsd const_1_3(%rip), %xmm5
    movsd %xmm2, %xmm8
    mulsd %xmm5, %xmm8
    
    movsd const_5_6(%rip), %xmm5
    movsd %xmm3, %xmm9
    mulsd %xmm5, %xmm9
    addsd %xmm9, %xmm8
    
    movsd const_neg_1_6(%rip), %xmm5
    movsd %xmm4, %xmm9
    mulsd %xmm5, %xmm9
    addsd %xmm9, %xmm8          # xmm8 = P3
    
    # For a simplified version, use q_C directly as q+ and q-
    # Store q+_C and q-_C (simplified as q_C)
    
    inc %r9d
    jmp .recon_var_loop
    
.recon_next_cell:
    inc %r10d
    jmp .recon_loop
    
.recon_done:
    
    # === PHASE 3: FLUX COMPUTATION ===
    # Loop over faces f = 0 to n
    xor %r10d, %r10d            # r10d = f
    
.flux_loop:
    cmp %r14d, %r10d
    jg .flux_done
    
    # Compute flux for face f (between cells f-1 and f)
    # For now, initialize to zero
    
    mov %r10d, %eax
    imul $40, %eax              # offset = f * 5 * 8
    lea (%r11,%rax), %rcx       # rcx = address of flux[5*f]
    
    movsd const_zero(%rip), %xmm0
    
    xor %r8d, %r8d              # component counter
.flux_comp_loop:
    cmp $5, %r8d
    jge .flux_next_face
    
    mov %r8d, %eax
    shl $3, %eax                # eax = component * 8
    movsd %xmm0, (%rcx,%rax)    # flux[5*f + component] = 0
    
    inc %r8d
    jmp .flux_comp_loop
    
.flux_next_face:
    inc %r10d
    jmp .flux_loop
    
.flux_done:
    
    add $2048, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
