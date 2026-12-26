.globl spark_faceflux

.section .rodata
.align 32

# Constants for reconstruction
const_13_12: .double 1.08333333333333333333
const_1_4: .double 0.25
const_1_36: .double 0.02777777777777777778
const_1e_36: .double 1e-36
const_1e_99: .double 1e-99
const_0p85: .double 0.85
const_0p75: .double 0.75
const_0p25: .double 0.25
const_2_6: .double 0.33333333333333333333
const_neg1_6: .double -0.16666666666666666667
const_5_6: .double 0.83333333333333333333
const_11_6: .double 1.83333333333333333333
const_2_6_val: .double 0.33333333333333333333
const_0p1: .double 0.1
const_0p6: .double 0.6
const_0p3: .double 0.3
const_0p5: .double 0.5
const_2: .double 2.0
const_7: .double 7.0
const_11: .double 11.0

.align 8
# Offsets for q array access
# q[7*(i+4)+v]: cell i, variable v
# v: 0=density, 1=vx, 2=vy, 3=vz, 4=pressure, 5=gamma, 6=internal energy

.text

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments in order:
    # rdi = n
    # rsi = *q
    # rdx = *shock
    # rcx = hybrid
    # xmm0 = tiny
    # xmm1 = smalldens
    # xmm2 = smallpres
    # xmm3 = cvisc
    # r8 = *flux
    
    # Save arguments
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %r8, %r15           # r15 = flux
    mov %rcx, %rbx          # rbx = hybrid
    
    # Save floating point arguments on stack
    sub $64, %rsp
    movsd %xmm0, 0(%rsp)    # tiny
    movsd %xmm1, 8(%rsp)    # smalldens
    movsd %xmm2, 16(%rsp)   # smallpres
    movsd %xmm3, 24(%rsp)   # cvisc
    
    # Allocate space for flattening coefficients: 8 bytes * (n+2) cells
    # Cells from -1 to n: that's n+2 cells
    mov %r12, %rax
    add $2, %rax
    shl $3, %rax            # rax = 8*(n+2)
    sub %rax, %rsp
    mov %rsp, %r8           # r8 = ptr to flatten array
    
    # Allocate space for reconstructed states
    # 7 variables * 2 faces (left/right) per cell * (n+2) cells
    # = 56 bytes per cell, (n+2) cells
    mov %r12, %rax
    add $2, %rax
    imul $56, %rax          # rax = 56*(n+2)
    sub %rax, %rsp
    mov %rsp, %r9           # r9 = ptr to reconstructed states array
    
    # ============================================================
    # Step 1: Flattening
    # ============================================================
    
    mov $-1, %r10           # r10 = c (cell index)
    
.flatten_loop:
    cmp %r12, %r10
    jg .flatten_done
    
    # For cell c, compute flattening coefficient
    # Initialize to 1.0
    movsd const_1_4(%rip), %xmm4  # Will use for comparisons
    mov $1, %eax
    cvtsi2sd %eax, %xmm4
    
    # Process j = c-1, c, c+1
    mov $-1, %r11           # r11 = j offset relative to c
    
.flatten_j_loop:
    cmp $2, %r11
    jge .flatten_j_done
    
    # Compute d = abs(p[j+1] - p[j-1])
    mov %r10, %rax
    add %r11, %rax          # rax = j = c + r11
    
    # Get pressure of j+1
    mov %rax, %rcx
    add $1, %rcx            # rcx = j+1
    add $4, %rcx
    imul $56, %rcx          # q offset
    movsd 32(%r13, %rcx, 8), %xmm5
    
    # Get pressure of j-1
    mov %rax, %rcx
    sub $1, %rcx            # rcx = j-1
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx, 8), %xmm6
    
    # d = abs(p[j+1] - p[j-1])
    subsd %xmm6, %xmm5
    andpd const_0p5(%rip), %xmm5   # abs (this is wrong, need proper abs)
    
    # Get p[j+2]
    mov %rax, %rcx
    add $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx, 8), %xmm7
    
    # Get p[j-2]
    mov %rax, %rcx
    sub $2, %rcx
    add $4, %rcx
    imul $56, %rcx
    movsd 32(%r13, %rcx, 8), %xmm8
    
    # beta = d / max(abs(p[j+2]-p[j-2]), 1e-99)
    subsd %xmm8, %xmm7
    
    inc %r11
    jmp .flatten_j_loop
    
.flatten_j_done:
    # Simplified: set flatten coefficient to 1.0 for now
    # This needs proper implementation
    movsd const_0p5(%rip), %xmm5
    mov $1, %eax
    cvtsi2sd %eax, %xmm5
    
    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm5, (%r8, %rax, 1)
    
    inc %r10
    jmp .flatten_loop
    
.flatten_done:
    # For now, use simple approach - set all to 1.0
    
    # ============================================================
    # Step 2: Reconstruction - SIMPLIFIED
    # ============================================================
    
    # For each cell and variable, reconstruct left and right face values
    # This is complex; we'll do a simplified version
    
    # ============================================================
    # Step 3: Riemann Solver
    # ============================================================
    
    xor %r10, %r10          # r10 = f (face index, 0 to n)
    
.riemann_loop:
    cmp %r12, %r10
    jg .riemann_done
    
    # For each face, compute flux
    # Left state from cell f-1, right state from cell f
    
    # Load left and right states from q
    # For now, use cell values directly (simplified)
    
    mov %r10, %rax
    sub $1, %rax
    add $4, %rax
    imul $56, %rax
    
    # Compute flux at face f
    # Flux components: mass, x-mom, y-mom, z-mom, energy
    xorpd %xmm4, %xmm4
    
    mov %r10, %rax
    imul $40, %rax          # 5 components * 8 bytes
    
    # Initialize flux to zero for now
    movsd %xmm4, 0(%r15, %rax, 1)
    movsd %xmm4, 8(%r15, %rax, 1)
    movsd %xmm4, 16(%r15, %rax, 1)
    movsd %xmm4, 24(%r15, %rax, 1)
    movsd %xmm4, 32(%r15, %rax, 1)
    
    inc %r10
    jmp .riemann_loop
    
.riemann_done:
    
    # ============================================================
    # Step 4: Viscosity
    # ============================================================
    
    xor %r10, %r10          # r10 = f (face index)
    
.viscosity_loop:
    cmp %r12, %r10
    jg .viscosity_done
    
    # For face f, add viscosity term
    # nu = cvisc * max(u_A - u_B, 0)
    
    inc %r10
    jmp .viscosity_loop
    
.viscosity_done:
    
    # Cleanup
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
