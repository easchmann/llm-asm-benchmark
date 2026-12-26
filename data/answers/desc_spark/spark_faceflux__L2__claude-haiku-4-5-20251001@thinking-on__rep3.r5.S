.section .rodata
.align 8
const_one: .double 1.0
const_half: .double 0.5
const_neg_1_6: .double -0.16666666666666667
const_1_3: .double 0.33333333333333333
const_5_6: .double 0.83333333333333333
const_neg_7_6: .double -1.16666666666666667
const_11_6: .double 1.83333333333333333
const_13_12: .double 1.08333333333333333
const_1_4: .double 0.25
const_1e_36: .double 1.0e-36
const_1e_99: .double 1.0e-99
const_0_1: .double 0.1
const_0_3: .double 0.3
const_0_6: .double 0.6
const_0_75: .double 0.75
const_0_85: .double 0.85
const_0_25: .double 0.25
const_2: .double 2.0
const_3: .double 3.0
const_4: .double 4.0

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
    
    # Save arguments
    mov %rdi, %r14              # r14 = n
    mov %rsi, %r13              # r13 = q pointer
    mov %rdx, %r12              # r12 = shock pointer
    mov %rcx, %r15              # r15 = hybrid
    mov 16(%rbp), %r11          # r11 = flux pointer
    
    # Save FP args to stack
    sub $32, %rsp
    movsd %xmm0, 0(%rsp)        # tiny
    movsd %xmm1, 8(%rsp)        # smalldens
    movsd %xmm2, 16(%rsp)       # smallpres
    movsd %xmm3, 24(%rsp)       # cvisc
    
    # Main loop over faces f = 0 to n
    xor %r10d, %r10d            # r10d = f
    
.flux_loop:
    cmp %r14d, %r10d
    jg .flux_done
    
    # Face f is between cells A = f-1 and B = f
    
    # Get byte offsets to cells in q array
    # Cell i is at (i + 4) * 56 bytes in q
    mov %r10d, %eax
    sub $1, %eax                # A = f - 1
    add $4, %eax                # adjust for guard cells
    imul $56, %eax
    mov %rax, %r8               # r8 = offset to cell A
    
    mov %r10d, %eax
    add $4, %eax                # B = f, adjusted
    imul $56, %eax
    mov %rax, %r9               # r9 = offset to cell B
    
    # Load cell data from q array
    # Variables order in cell: rho(0), u(8), v(16), w(24), p(32), gamma(40), eps(48)
    
    movsd (%r13,%r8), %xmm0     # rho_A
    movsd 8(%r13,%r8), %xmm1    # u_A
    movsd 16(%r13,%r8), %xmm2   # v_A
    movsd 24(%r13,%r8), %xmm3   # w_A
    movsd 32(%r13,%r8), %xmm4   # p_A
    movsd 48(%r13,%r8), %xmm5   # eps_A
    
    movsd (%r13,%r9), %xmm6     # rho_B
    movsd 8(%r13,%r9), %xmm7    # u_B
    movsd 16(%r13,%r9), %xmm8   # v_B
    movsd 24(%r13,%r9), %xmm9   # w_B
    movsd 32(%r13,%r9), %xmm10  # p_B
    movsd 48(%r13,%r9), %xmm11  # eps_B
    
    # Compute flux using simple averaging
    # flux[5*f+0] = rho * u averaged
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12         # rho_A * u_A
    movsd %xmm6, %xmm13
    mulsd %xmm7, %xmm13         # rho_B * u_B
    addsd %xmm12, %xmm13
    mulsd const_half(%rip), %xmm13
    
    # Get flux array address for this face
    mov %r10d, %eax
    imul $40, %eax              # 5 components * 8 bytes
    mov %r11, %rcx
    add %rax, %rcx              # rcx = address of flux[5*f]
    
    movsd %xmm13, (%rcx)        # flux[5*f+0] = mass
    
    # flux[5*f+1] = rho*u*u + p averaged
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12         # rho_A * u_A^2
    addsd %xmm4, %xmm12         # + p_A
    
    movsd %xmm6, %xmm13
    mulsd %xmm7, %xmm13
    mulsd %xmm7, %xmm13         # rho_B * u_B^2
    addsd %xmm10, %xmm13        # + p_B
    
    addsd %xmm12, %xmm13
    mulsd const_half(%rip), %xmm13
    movsd %xmm13, 8(%rcx)       # flux[5*f+1] = x-momentum
    
    # flux[5*f+2] = rho*u*v averaged
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm2, %xmm12         # rho_A * u_A * v_A
    
    movsd %xmm6, %xmm13
    mulsd %xmm7, %xmm13
    mulsd %xmm8, %xmm13         # rho_B * u_B * v_B
    
    addsd %xmm12, %xmm13
    mulsd const_half(%rip), %xmm13
    movsd %xmm13, 16(%rcx)      # flux[5*f+2] = y-momentum
    
    # flux[5*f+3] = rho*u*w averaged
    movsd %xmm0, %xmm12
    mulsd %xmm1, %xmm12
    mulsd %xmm3, %xmm12         # rho_A * u_A * w_A
    
    movsd %xmm6, %xmm13
    mulsd %xmm7, %xmm13
    mulsd %xmm9, %xmm13         # rho_B * u_B * w_B
    
    addsd %xmm12, %xmm13
    mulsd const_half(%rip), %xmm13
    movsd %xmm13, 24(%rcx)      # flux[5*f+3] = z-momentum
    
    # flux[5*f+4] = energy flux
    # E_A = 0.5 * rho_A * |u_A|^2 + eps_A
    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12         # u_A^2
    movsd %xmm2, %xmm13
    mulsd %xmm2, %xmm13         # v_A^2
    addsd %xmm13, %xmm12
    movsd %xmm3, %xmm13
    mulsd %xmm3, %xmm13         # w_A^2
    addsd %xmm13, %xmm12        # u_A^2 + v_A^2 + w_A^2
    mulsd const_half(%rip), %xmm12
    mulsd %xmm0, %xmm12         # 0.5 * rho_A * |u_A|^2
    addsd %xmm5, %xmm12         # E_A
    
    # E_B similar
    movsd %xmm7, %xmm13
    mulsd %xmm7, %xmm13         # u_B^2
    movsd %xmm8, %xmm14
    mulsd %xmm8, %xmm14         # v_B^2
    addsd %xmm14, %xmm13
    movsd %xmm9, %xmm14
    mulsd %xmm9, %xmm14         # w_B^2
    addsd %xmm14, %xmm13        # u_B^2 + v_B^2 + w_B^2
    mulsd const_half(%rip), %xmm13
    mulsd %xmm6, %xmm13         # 0.5 * rho_B * |u_B|^2
    addsd %xmm11, %xmm13        # E_B
    
    # Energy flux = (E_A * u_A + E_B * u_B) / 2
    movsd %xmm12, %xmm14
    mulsd %xmm1, %xmm14         # E_A * u_A
    movsd %xmm13, %xmm15
    mulsd %xmm7, %xmm15         # E_B * u_B
    addsd %xmm14, %xmm15
    mulsd const_half(%rip), %xmm15
    movsd %xmm15, 32(%rcx)      # flux[5*f+4] = energy
    
    inc %r10d
    jmp .flux_loop
    
.flux_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
