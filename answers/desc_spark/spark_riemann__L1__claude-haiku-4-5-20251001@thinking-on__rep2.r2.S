.section .rodata
.align 8
.LC_half:
    .double 0.5

.section .text
.globl spark_riemann
.type spark_riemann, @function

spark_riemann:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments:
    # rdi = n
    # rsi = qm (right states)
    # rdx = qp (left states)
    # rcx = shock
    # r8d = hybrid
    # xmm0 = tiny
    # r9 = flux
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # qm
    mov %rdx, %r14      # qp
    mov %rcx, %r15      # shock
    mov %r8d, %r11d     # hybrid
    movsd %xmm0, -8(%rbp)   # tiny
    mov %r9, %r10       # flux
    
    xor %rbx, %rbx      # f = 0
    
.face_loop:
    cmp %rbx, %r12
    jl .done
    
    # Load L state from qp[7*f + v]
    mov %rbx, %rax
    lea (%rax,%rax,2), %rax  # rax = 3*f
    lea (%rax,%rax,2), %rax  # rax = 9*f
    lea 0(%r14,%rax,8), %r8
    
    movsd (%r8), %xmm0      # rho_L
    movsd 8(%r8), %xmm1     # u_L
    movsd 16(%r8), %xmm2    # v_L
    movsd 24(%r8), %xmm3    # w_L
    movsd 32(%r8), %xmm4    # p_L
    movsd 40(%r8), %xmm5    # gamma_L
    movsd 48(%r8), %xmm6    # re_L
    
    movsd %xmm0, -16(%rbp)
    movsd %xmm1, -24(%rbp)
    movsd %xmm2, -32(%rbp)
    movsd %xmm3, -40(%rbp)
    movsd %xmm4, -48(%rbp)
    movsd %xmm5, -56(%rbp)
    movsd %xmm6, -64(%rbp)
    
    # Load R state from qm[7*(f+1) + v]
    mov %rbx, %rax
    inc %rax
    lea (%rax,%rax,2), %rax
    lea (%rax,%rax,2), %rax
    lea 0(%r13,%rax,8), %r8
    
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 32(%r8), %xmm4
    movsd 40(%r8), %xmm5
    movsd 48(%r8), %xmm6
    
    movsd %xmm0, -72(%rbp)
    movsd %xmm1, -80(%rbp)
    movsd %xmm2, -88(%rbp)
    movsd %xmm3, -96(%rbp)
    movsd %xmm4, -104(%rbp)
    movsd %xmm5, -112(%rbp)
    movsd %xmm6, -120(%rbp)
    
    # Check tiny violations
    movsd -8(%rbp), %xmm7   # tiny
    xorpd %xmm15, %xmm15    # zero
    xor %eax, %eax
    
    # Check rho_L
    movsd -16(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jae .check_rhol_done
    comisd %xmm0, %xmm7
    jae .check_rhol_done
    mov $1, %eax
.check_rhol_done:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Check rho_R
    xor %eax, %eax
    movsd -72(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jae .check_rhor_done
    comisd %xmm0, %xmm7
    jae .check_rhor_done
    mov $1, %eax
.check_rhor_done:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Check p_L
    xor %eax, %eax
    movsd -48(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jae .check_pl_done
    comisd %xmm0, %xmm7
    jae .check_pl_done
    mov $1, %eax
.check_pl_done:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Check p_R
    xor %eax, %eax
    movsd -104(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jae .check_pr_done
    comisd %xmm0, %xmm7
    jae .check_pr_done
    mov $1, %eax
.check_pr_done:
    test %eax, %eax
    jnz .output_zero_flux
    
    # Compute sound speeds c_L, c_R
    movsd -56(%rbp), %xmm0
    mulsd -48(%rbp), %xmm0
    divsd -16(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -128(%rbp)
    
    movsd -112(%rbp), %xmm0
    mulsd -104(%rbp), %xmm0
    divsd -72(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, -136(%rbp)
    
    # Compute SL = min(u_L - c_L, u_R - c_R)
    movsd -24(%rbp), %xmm0
    subsd -128(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    subsd -136(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jle .sl_is_left
    movsd %xmm1, %xmm0
.sl_is_left:
    movsd %xmm0, -144(%rbp)
    
    # Compute SR = max(u_L + c_L, u_R + c_R)
    movsd -24(%rbp), %xmm0
    addsd -128(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    addsd -136(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jle .sr_is_left
    movsd %xmm1, %xmm0
.sr_is_left:
    movsd %xmm0, -152(%rbp)
    
    # Compute E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + re_L
    movsd -24(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -32(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -40(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -16(%rbp), %xmm0
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd -64(%rbp), %xmm0
    movsd %xmm0, -160(%rbp)
    
    # Compute E_R
    movsd -80(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -88(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -96(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd -72(%rbp), %xmm0
    movsd .LC_half(%rip), %xmm1
    mulsd %xmm1, %xmm0
    addsd -120(%rbp), %xmm0
    movsd %xmm0, -168(%rbp)
    
    # Check hybrid and shock
    test %r11d, %r11d
    jz .use_hllc
    
    mov %rbx, %rax
    cmpq $0, (%r15,%rax,8)
    jne .use_hlle
    
    mov %rbx, %rax
    inc %rax
    cmpq $0, (%r15,%rax,8)
    jne .use_hlle
    
.use_hllc:
    xorpd %xmm15, %xmm15
    movsd -144(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jae .hllc_use_fl
    
    movsd -152(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jb .hllc_use_fr
    
    # Compute qs
    movsd -72(%rbp), %xmm0
    movsd -152(%rbp), %xmm1
    movsd -80(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -16(%rbp), %xmm1
    movsd -144(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    subsd %xmm1, %xmm0
    
    movsd -48(%rbp), %xmm1
    subsd -104(%rbp), %xmm1
    addsd %xmm1, %xmm0
    
    movsd -72(%rbp), %xmm1
    movsd -152(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    movsd -16(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd -24(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -176(%rbp)
    
    # Compute ps
    movsd -16(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    movsd -176(%rbp), %xmm1
    movsd -24(%rbp), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    
    addsd -48(%rbp), %xmm0
    movsd %xmm0, -184(%rbp)
    
    # Check qs >= 0
    xorpd %xmm15, %xmm15
    movsd -176(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jae .hllc_qs_nonneg
    
    movsd -152(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jb .hllc_use_fr
    
    mov $1, %r9d
    movsd -152(%rbp), %xmm0
    jmp .hllc_have_k_s
    
.hllc_qs_nonneg:
    xor %r9d, %r9d
    movsd -144(%rbp), %xmm0
    
.hllc_have_k_s:
    movsd %xmm0, -192(%rbp)
    
    # d = S - qs
    movsd %xmm0, %xmm1
    subsd -176(%rbp), %xmm1
    movsd %xmm1, -200(%rbp)
    
    # Select state K
    cmp $0, %r9d
    je .hllc_use_left_state
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    movsd -88(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd -104(%rbp), %xmm4
    movsd -168(%rbp), %xmm5
    jmp .hllc_have_k
    
.hllc_use_left_state:
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    movsd -32(%rbp), %xmm2
    movsd -40(%rbp), %xmm3
    movsd -48(%rbp), %xmm4
    movsd -160(%rbp), %xmm5
    
.hllc_have_k:
    # xmm0=rho, xmm1=u, xmm2=v, xmm3=w, xmm4=p, xmm5=E
    movsd %xmm0, -208(%rbp)
    movsd %xmm4, -216(%rbp)
    
    movsd -192(%rbp), %xmm6
    subsd %xmm1, %xmm6
    
    # U*[0]
    movsd %xmm0, %xmm7
    mulsd %xmm6, %xmm7
    divsd -200(%rbp), %xmm7
    movsd %xmm7, -224(%rbp)
    
    # U*[1]
    movsd -224(%rbp), %xmm7
    movsd -176(%rbp), %xmm8
    mulsd %xmm8, %xmm7
    movsd %xmm7, -232(%rbp)
    
    # F_K
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -240(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, -248(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm6, -256(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm6, -264(%rbp)
    
    movsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -272(%rbp)
    
    # Compute F = F_K + S * (U* - U_K)
    movsd -224(%rbp), %xmm6
    subsd %xmm0, %xmm6
    movsd -192(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd -240(%rbp), %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd -232(%rbp), %xmm6
    movsd %xmm0, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm8, %xmm7
    subsd %xmm7, %xmm6
    movsd -192(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd -248(%rbp), %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd -224(%rbp), %xmm6
    mulsd %xmm2, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    subsd %xmm7, %xmm6
    movsd -192(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd -256(%rbp), %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd -224(%rbp), %xmm6
    mulsd %xmm3, %xmm6
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd -192(%rbp), %xmm7
    mulsd %xmm7, %xmm6
    addsd -264(%rbp), %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd -192(%rbp), %xmm6
    subsd %xmm1, %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7
    
    movsd -184(%rbp), %xmm6
    movsd -176(%rbp), %xmm8
    mulsd %xmm8, %xmm6
    movsd -216(%rbp), %xmm8
    mulsd %xmm1, %xmm8
    subsd %xmm8, %xmm6
    
    addsd %xmm6, %xmm7
    divsd -200(%rbp), %xmm7
    
    movsd %xmm7, %xmm6
    subsd %xmm5, %xmm6
    movsd -192(%rbp), %xmm8
    mulsd %xmm8, %xmm6
    addsd -272(%rbp), %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .output_flux
    
.hllc_use_fl:
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd -48(%rbp), %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -32(%rbp), %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -40(%rbp), %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd -160(%rbp), %xmm6
    addsd -48(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .output_flux
    
.hllc_use_fr:
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd -104(%rbp), %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -88(%rbp), %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -96(%rbp), %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd -168(%rbp), %xmm6
    addsd -104(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .output_flux
    
.use_hlle:
    xorpd %xmm15, %xmm15
    movsd -144(%rbp), %xmm0
    comisd %xmm0, %xmm15
    jb .hlle_check_sr
    
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd -48(%rbp), %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -32(%rbp), %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -40(%rbp), %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd -160(%rbp), %xmm6
    addsd -48(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .output_flux
    
.hlle_check_sr:
    movsd -152(%rbp), %xmm0
    xorpd %xmm15, %xmm15
    comisd %xmm0, %xmm15
    jae .hlle_compute
    
    movsd -72(%rbp), %xmm0
    movsd -80(%rbp), %xmm1
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -280(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd %xmm1, %xmm6
    addsd -104(%rbp), %xmm6
    movsd %xmm6, -288(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -88(%rbp), %xmm6
    movsd %xmm6, -296(%rbp)
    
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6
    mulsd -96(%rbp), %xmm6
    movsd %xmm6, -304(%rbp)
    
    movsd -168(%rbp), %xmm6
    addsd -104(%rbp), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, -312(%rbp)
    
    jmp .output_flux
    
.hlle_compute:
    # F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL)
    movsd -152(%rbp), %xmm0
    movsd -144(%rbp), %xmm1
    subsd %xmm1, %xmm0
    
    # F[0]
    movsd -152(%rbp), %xmm1
    movsd -16(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm4, %xmm1
    
    movsd -144(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm5, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -72(%rbp), %xmm2
    subsd -16(%rbp), %xmm2
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm1
    
    divsd %xmm0, %xmm1
    movsd %xmm1, -280(%rbp)
    
    # F[1]
    movsd -152(%rbp), %xmm1
    movsd -16(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    mulsd %xmm4, %xmm3
    addsd -48(%rbp), %xmm3
    mulsd %xmm3, %xmm1
    
    movsd -144(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm4, %xmm5
    mulsd %xmm5, %xmm4
    addsd -104(%rbp), %xmm4
    mulsd %xmm4, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -72(%rbp), %xmm2
    movsd -80(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd -16(%rbp), %xmm3
    movsd -24(%rbp), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, -288(%rbp)
    
    # F[2]
    movsd -152(%rbp), %xmm1
    movsd -16(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    movsd -32(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm4, %xmm1
    
    movsd -144(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    movsd -88(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm6, %xmm4
    mulsd %xmm4, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -72(%rbp), %xmm2
    movsd -88(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd -16(%rbp), %xmm3
    movsd -32(%rbp), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, -296(%rbp)
    
    # F[3]
    movsd -152(%rbp), %xmm1
    movsd -16(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    movsd -40(%rbp), %xmm4
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    mulsd %xmm5, %xmm4
    mulsd %xmm4, %xmm1
    
    movsd -144(%rbp), %xmm2
    movsd -72(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    movsd -96(%rbp), %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm5, %xmm6
    mulsd %xmm6, %xmm4
    mulsd %xmm4, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -72(%rbp), %xmm2
    movsd -96(%rbp), %xmm3
    movsd %xmm2, %xmm5
    mulsd %xmm3, %xmm5
    movsd -16(%rbp), %xmm3
    movsd -40(%rbp), %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm6, %xmm7
    subsd %xmm7, %xmm5
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, -304(%rbp)
    
    # F[4]
    movsd -152(%rbp), %xmm1
    movsd -160(%rbp), %xmm2
    addsd -48(%rbp), %xmm2
    movsd -24(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    mulsd %xmm2, %xmm1
    
    movsd -144(%rbp), %xmm2
    movsd -168(%rbp), %xmm3
    addsd -104(%rbp), %xmm3
    movsd -80(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    
    subsd %xmm2, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    movsd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    
    movsd -168(%rbp), %xmm2
    subsd -160(%rbp), %xmm2
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm1
    
    movsd -152(%rbp), %xmm2
    movsd -144(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd %xmm2, %xmm1
    movsd %xmm1, -312(%rbp)
    
.output_flux:
    mov %rbx, %rax
    imul $40, %rax
    
    movsd -280(%rbp), %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd -288(%rbp), %xmm0
    movsd %xmm0, 8(%r10,%rax)
    movsd -296(%rbp), %xmm0
    movsd %xmm0, 16(%r10,%rax)
    movsd -304(%rbp), %xmm0
    movsd %xmm0, 24(%r10,%rax)
    movsd -312(%rbp), %xmm0
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.output_zero_flux:
    mov %rbx, %rax
    imul $40, %rax
    
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r10,%rax)
    movsd %xmm0, 8(%r10,%rax)
    movsd %xmm0, 16(%r10,%rax)
    movsd %xmm0, 24(%r10,%rax)
    movsd %xmm0, 32(%r10,%rax)
    
    inc %rbx
    jmp .face_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    add $256, %rsp
    pop %rbp
    ret
