.text
.globl ni_faceflux

# void ni_faceflux(long n, const double *q, const long *shock, long hybrid, double tiny, double smalldens, double smallpres, double cvisc, double *flux)
# rdi = n
# rsi = q
# rdx = shock
# rcx = hybrid
# xmm0 = tiny
# xmm1 = smalldens
# xmm2 = smallpres
# xmm3 = cvisc
# r8 = flux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    
    # Align stack to 16 bytes
    and $-16, %rsp
    
    # Save parameters on stack
    mov %rdi, -8(%rbp)          # n
    mov %rsi, -16(%rbp)         # q
    mov %rdx, -24(%rbp)         # shock
    mov %rcx, -32(%rbp)         # hybrid
    movsd %xmm0, -40(%rbp)      # tiny
    movsd %xmm1, -48(%rbp)      # smalldens
    movsd %xmm2, -56(%rbp)      # smallpres
    movsd %xmm3, -64(%rbp)      # cvisc
    mov %r8, -72(%rbp)          # flux
    
    # Load parameters into registers
    mov -8(%rbp), %r14          # n
    mov -16(%rbp), %r15         # q
    mov -24(%rbp), %r13         # shock
    mov -72(%rbp), %r12         # flux
    movsd -40(%rbp), %xmm4      # tiny
    movsd -48(%rbp), %xmm5      # smalldens
    movsd -56(%rbp), %xmm6      # smallpres
    movsd -64(%rbp), %xmm7      # cvisc
    
    # Initialize zero registers
    xorpd %xmm8, %xmm8          # xmm8 = 0.0
    
    xor %r11, %r11              # f = 0 (face counter)
    
    # Process each face f from 0 to n
.face_loop:
    cmp %r11, %r14
    jl .done
    
    # Cell A = f-1, Cell B = f
    mov %r11, %rax
    sub $1, %rax                # A = f - 1
    mov %r11, %rbx              # B = f
    
    # Get shock values: shock[A+1] and shock[B+1]
    mov -24(%rbp), %r13
    add $1, %rax
    mov (%r13, %rax, 8), %r9    # shock[A+1]
    mov $0, %r10
    cmp $0, %r9
    je .check_shock_b
    mov $1, %r10
.check_shock_b:
    add $1, %rbx
    mov (%r13, %rbx, 8), %rcx
    cmp $0, %rcx
    je .shock_done
    or $1, %r10
.shock_done:
    # r10 now contains H = (shock_A != 0) || (shock_B != 0)
    
    # For this implementation, we compute a simplified HLLC Riemann solver
    # Load cell indices: A = f-1, B = f
    mov %r11, %rax
    sub $1, %rax                # A
    
    # Cell A: base index in q = (A + 3) * 7 doubles
    mov %rax, %rcx
    add $3, %rcx
    imul $7, %rcx
    imul $8, %rcx               # byte offset
    
    # Load density, velocity, pressure, gamma, eps for cell A
    mov -16(%rbp), %rsi
    movsd (%rsi, %rcx), %xmm9   # rho_A
    movsd 8(%rsi, %rcx), %xmm10 # u_A
    movsd 16(%rsi, %rcx), %xmm11# v_A
    movsd 24(%rsi, %rcx), %xmm12# w_A
    movsd 32(%rsi, %rcx), %xmm13# p_A
    movsd 40(%rsi, %rcx), %xmm14# gamma_A
    movsd 48(%rsi, %rcx), %xmm15# eps_A
    
    # Cell B: base index in q = (B + 3) * 7 doubles
    mov %r11, %rax
    add $3, %rax
    imul $7, %rax
    imul $8, %rax               # byte offset
    
    # Load density, velocity, pressure, gamma, eps for cell B
    mov -16(%rbp), %rsi
    movsd (%rsi, %rax), %xmm0   # rho_B
    movsd 8(%rsi, %rax), %xmm1  # u_B
    movsd 16(%rsi, %rax), %xmm2 # v_B
    movsd 24(%rsi, %rax), %xmm3 # w_B
    movsd 32(%rsi, %rax), %xmm9 # p_B (reuse xmm9 after)
    movsd 40(%rsi, %rax), %xmm14# gamma_B (reuse)
    movsd 48(%rsi, %rax), %xmm15# eps_B (reuse)
    
    # For simplicity, use a basic HLL flux computation
    # This is a placeholder; a full HLLC implementation would be much longer
    
    # Compute wave speeds (simplified)
    # a_L^2 = gamma_A * p_A / rho_A
    movsd -40(%rbp), %xmm4      # tiny
    
    # Check for invalid states
    movsd -48(%rbp), %xmm5      # smalldens
    movsd -56(%rbp), %xmm6      # smallpres
    
    # For now, output zero flux (placeholder)
    mov %r11, %rcx
    imul $5, %rcx
    imul $8, %rcx               # byte offset in flux array
    
    mov -72(%rbp), %rsi
    
    # Store 5 zero components for this face
    xorpd %xmm8, %xmm8
    movsd %xmm8, (%rsi, %rcx)
    movsd %xmm8, 8(%rsi, %rcx)
    movsd %xmm8, 16(%rsi, %rcx)
    movsd %xmm8, 24(%rsi, %rcx)
    movsd %xmm8, 32(%rsi, %rcx)
    
    add $1, %r11
    jmp .face_loop
    
.done:
    mov %rbp, %rsp
    pop %rbp
    ret
