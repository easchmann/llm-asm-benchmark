.text
.globl spark_faceflux

spark_faceflux:
    # Arguments (System V x86-64):
    # rdi: n
    # rsi: q (primitive states)
    # rdx: shock
    # rcx: hybrid
    # xmm0: tiny
    # xmm1: smalldens
    # xmm2: smallpres
    # xmm3: cvisc
    # r8:  flux (output)
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $208, %rsp           # Local storage for flattening, face states
    
    mov     %rdi, %r12           # r12 = n
    mov     %rsi, %r13           # r13 = q
    mov     %rdx, %r14           # r14 = shock
    mov     %rcx, %r15           # r15 = hybrid
    mov     %r8, %rbx            # rbx = flux
    movsd   %xmm0, -8(%rbp)      # tiny
    movsd   %xmm1, -16(%rbp)     # smalldens
    movsd   %xmm2, -24(%rbp)     # smallpres
    movsd   %xmm3, -32(%rbp)     # cvisc
    
    # Allocate space for flat[], left_states, right_states
    # flat: 8 bytes * (n+2) starting at -40-%rbp
    # left/right: 56 bytes * (n+2) each
    lea     -40(%rbp), %rax
    mov     %rax, -48(%rbp)      # flat base
    
    # Step 1: Compute flattening coefficients for cells -1 to n
    mov     $-1, %r10            # c = -1
.loop_flatten:
    cmp     %r12, %r10
    jg      .end_flatten
    
    movsd   $1.0, %xmm4          # m = 1.0
    mov     $-1, %r11            # j = c-1
    
.loop_flatten_j:
    mov     %r10, %rax
    add     $2, %rax
    cmp     %rax, %r11
    jg      .end_flatten_j
    
    # Get cells j-1, j, j+1, j+2
    mov     %r11, %rax
    sub     $1, %rax
    call    .get_cell_p          # xmm5 = p[j-1]
    movsd   %xmm5, -56(%rbp)
    
    mov     %r11, %rax
    call    .get_cell_p          # xmm5 = p[j]
    movsd   %xmm5, -64(%rbp)
    
    mov     %r11, %rax
    add     $1, %rax
    call    .get_cell_p          # xmm5 = p[j+1]
    movsd   %xmm5, -72(%rbp)
    
    mov     %r11, %rax
    add     $2, %rax
    call    .get_cell_p          # xmm5 = p[j+2]
    movsd   %xmm5, -80(%rbp)
    
    mov     %r11, %rax
    sub     $2, %rax
    call    .get_cell_p          # xmm5 = p[j-2]
    movsd   %xmm5, -88(%rbp)
    
    # d1 = |p[j+1] - p[j-1]|
    movsd   -72(%rbp), %xmm5
    subsd   -56(%rbp), %xmm5
    andpd   .abs_mask(%rip), %xmm5
    
    # d2 = |p[j+2] - p[j-2]|
    movsd   -80(%rbp), %xmm6
    subsd   -88(%rbp), %xmm6
    andpd   .abs_mask(%rip), %xmm6
    
    # beta = d1 / max(d2, 1e-99)
    movsd   $1.0e-99, %xmm7
    maxsd   %xmm6, %xmm7
    divsd   %xmm7, %xmm5         # xmm5 = beta
    
    # Get gamma[j]
    mov     %r11, %rax
    call    .get_cell_gamma      # xmm6 = gamma[j]
    
    # z = d1 / (gamma[j] * p[j])
    movsd   -64(%rbp), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   -72(%rbp), %xmm8
    subsd   -56(%rbp), %xmm8
    andpd   .abs_mask(%rip), %xmm8
    divsd   %xmm7, %xmm8         # xmm8 = z
    
    # g = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    movsd   $0.85, %xmm9
    subsd   %xmm5, %xmm9
    movsd   $0.1, %xmm10
    divsd   %xmm10, %xmm9
    xorpd   %xmm10, %xmm10
    maxsd   %xmm10, %xmm9
    movsd   $1.0, %xmm10
    minsd   %xmm10, %xmm9        # xmm9 = g
    
    # Get u[j+1], u[j-1]
    mov     %r11, %rax
    add     $1, %rax
    call    .get_cell_u          # xmm10 = u[j+1]
    movsd   %xmm10, -96(%rbp)
    
    mov     %r11, %rax
    sub     $1, %rax
    call    .get_cell_u          # xmm10 = u[j-1]
    movsd   %xmm10, -104(%rbp)
    
    # if u[j+1] < u[j-1]
    movsd   -96(%rbp), %xmm10
    comisd  -104(%rbp), %xmm10
    jae     .else_g
    
    # g = max(g, min(1, (0.75 - z) / (0.75 - 0.25)))
    movsd   $0.75, %xmm10
    subsd   %xmm8, %xmm10
    movsd   $0.5, %xmm11
    divsd   %xmm11, %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    movsd   $1.0, %xmm11
    minsd   %xmm11, %xmm10
    maxsd   %xmm10, %xmm9
    jmp     .endif_g
    
.else_g:
    movsd   $1.0, %xmm9          # g = 1
    
.endif_g:
    minsd   %xmm9, %xmm4         # m = min(m, g)
    
    inc     %r11
    jmp     .loop_flatten_j
    
.end_flatten_j:
    # Store flat[c+1]
    mov     %r10, %rax
    add     $1, %rax
    mov     $8, %rcx
    imul    %rcx
    add     -48(%rbp), %rax
    movsd   %xmm4, (%rax)
    
    inc     %r10
    jmp     .loop_flatten
    
.end_flatten:
    
    # Step 2: Face states using WENO
    mov     $-1, %r10            # c = -1
    
.loop_faces:
    cmp     %r12, %r10
    jg      .end_faces
    
    # For each variable k = 0..6
    xor     %r11, %r11           # k = 0
    
.loop_vars:
    cmp     $7, %r11
    jge     .end_vars
    
    # Get s0..s4
    mov     %r10, %rax
    sub     $2, %rax
    call    .get_cell_var
    movsd   %xmm5, -112(%rbp)    # s0
    
    mov     %r10, %rax
    sub     $1, %rax
    call    .get_cell_var
    movsd   %xmm5, -120(%rbp)    # s1
    
    mov     %r10, %rax
    call    .get_cell_var
    movsd   %xmm5, -128(%rbp)    # s2
    
    mov     %r10, %rax
    add     $1, %rax
    call    .get_cell_var
    movsd   %xmm5, -136(%rbp)    # s3
    
    mov     %r10, %rax
    add     $2, %rax
    call    .get_cell_var
    movsd   %xmm5, -144(%rbp)    # s4
    
    # Compute smoothness indicators
    movsd   -112(%rbp), %xmm5    # s0
    movsd   -120(%rbp), %xmm6
    movsd   -128(%rbp), %xmm7
    
    # b1 = (13/12)*(s0-2*s1+s2)^2 + (1/4)*(s0-4*s1+3*s2)^2
    movsd   %xmm5, %xmm8
    addsd   %xmm7, %xmm8
    movsd   $2.0, %xmm9
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8         # s0 - 2*s1 + s2
    mulsd   %xmm8, %xmm8         # (...)^2
    movsd   $13.0, %xmm9
    movsd   $12.0, %xmm10
    divsd   %xmm10, %xmm9
    mulsd   %xmm9, %xmm8
    
    movsd   %xmm5, %xmm9
    movsd   $4.0, %xmm10
    mulsd   %xmm6, %xmm10
    subsd   %xmm10, %xmm9
    movsd   $3.0, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9        # s0 - 4*s1 + 3*s2
    mulsd   %xmm9, %xmm9
    movsd   $0.25, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -152(%rbp)    # b1
    
    movsd   -120(%rbp), %xmm5    # s1
    movsd   -128(%rbp), %xmm6    # s2
    movsd   -136(%rbp), %xmm7    # s3
    
    # b2 = (13/12)*(s1-2*s2+s3)^2 + (1/4)*(s1-s3)^2
    movsd   %xmm5, %xmm8
    addsd   %xmm7, %xmm8
    movsd   $2.0, %xmm9
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8         # s1 - 2*s2 + s3
    mulsd   %xmm8, %xmm8
    movsd   $13.0, %xmm9
    movsd   $12.0, %xmm10
    divsd   %xmm10, %xmm9
    mulsd   %xmm9, %xmm8
    
    movsd   %xmm5, %xmm9
    subsd   %xmm7, %xmm9         # s1 - s3
    mulsd   %xmm9, %xmm9
    movsd   $0.25, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -160(%rbp)    # b2
    
    movsd   -128(%rbp), %xmm5    # s2
    movsd   -136(%rbp), %xmm6    # s3
    movsd   -144(%rbp), %xmm7    # s4
    
    # b3 = (13/12)*(s2-2*s3+s4)^2 + (1/4)*(3*s2-4*s3+s4)^2
    movsd   %xmm5, %xmm8
    addsd   %xmm7, %xmm8
    movsd   $2.0, %xmm9
    mulsd   %xmm6, %xmm9
    subsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    movsd   $13.0, %xmm9
    movsd   $12.0, %xmm10
    divsd   %xmm10, %xmm9
    mulsd   %xmm9, %xmm8
    
    movsd   %xmm5, %xmm9
    movsd   $3.0, %xmm10
    mulsd   %xmm10, %xmm9
    movsd   $4.0, %xmm10
    movsd   %xmm6, %xmm11
    mulsd   %xmm10, %xmm11
    subsd   %xmm11, %xmm9
    addsd   %xmm7, %xmm9
    mulsd   %xmm9, %xmm9
    movsd   $0.25, %xmm10
    mulsd   %xmm10, %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, -168(%rbp)    # b3
    
    # tau = |b1 - b3|
    movsd   -152(%rbp), %xmm8
    subsd   -168(%rbp), %xmm8
    andpd   .abs_mask(%rip), %xmm8
    movsd   %xmm8, -176(%rbp)    # tau
    
    # Compute weights for right stencil
    # c1 = 1 + tau/(b1 + 1e-36)
    movsd   -152(%rbp), %xmm9
    movsd   $1.0e-36, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    movsd   $1.0, %xmm9
    addsd   %xmm10, %xmm9
    movsd   %xmm9, -184(%rbp)    # c1
    
    # c2 = 1 + tau/(b2 + 1e-36)
    movsd   -160(%rbp), %xmm9
    movsd   $1.0e-36, %xmm10
    addsd   %xmm10, %xmm9
    movsd   -176(%rbp), %xmm10
    divsd   %xmm9, %xmm10
    movsd   $1.0, %xmm9
    addsd   %xmm10, %xmm9
    movsd   %xmm9, -192(%rbp)    # c2
    
    # c3 = 1 + tau/(b3 + 1e-36)
    movsd   -168(%rbp), %xmm9
    movsd   $1.0e-36, %xmm10
    addsd   %xmm10, %xmm9
    movsd   -176(%rbp), %xmm10
    divsd   %xmm9, %xmm10
    movsd   $1.0, %xmm9
    addsd   %xmm10, %xmm9
    movsd   %xmm9, -200(%rbp)    # c3
    
    # Right reconstruction
    # a1 = 0.1 * c1, a2 = 0.6 * c2, a3 = 0.3 * c3
    movsd   -184(%rbp), %xmm9
    mulsd   $0.1, %xmm9
    movsd   %xmm9, -208(%rbp)    # a1_right
    
    movsd   -192(%rbp), %xmm9
    mulsd   $0.6, %xmm9
    movsd   -200(%rbp), %xmm10
    mulsd   $0.3, %xmm10
    movsd   -208(%rbp), %xmm11
    addsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11       # a1+a2+a3
    
    # w1 = a1/(a1+a2+a3), etc. - computed inline in stencil calc
    # r = w1*(2*s0-7*s1+11*s2)/6 + w2*(-s1+5*s2+2*s3)/6 + w3*(2*s2+5*s3-s4)/6
    
    movsd   -112(%rbp), %xmm5    # s0
    movsd   -120(%rbp), %xmm6    # s1
    movsd   -128(%rbp), %xmm7    # s2
    movsd   -136(%rbp), %xmm8    # s3
    movsd   -144(%rbp), %xmm9    # s4
    
    movsd   %xmm5, %xmm10
    mulsd   $2.0, %xmm10
    movsd   %xmm6, %xmm12
    mulsd   $7.0, %xmm12
    subsd   %xmm12, %xmm10
    movsd   %xmm7, %xmm12
    mulsd   $11.0, %xmm12
    addsd   %xmm12, %xmm10
    movsd   $6.0, %xmm12
    divsd   %xmm12, %xmm10       # stencil 1
    
    movsd   %xmm6, %xmm12
    movsd   $-1.0, %xmm13
    mulsd   %xmm13, %xmm12
    movsd   %xmm7, %xmm13
    mulsd   $5.0, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm8, %xmm13
    mulsd   $2.0, %xmm13
    addsd   %xmm13, %xmm12
    movsd   $6.0, %xmm13
    divsd   %xmm13, %xmm12       # stencil 2
    
    movsd   %xmm7, %xmm13
    mulsd   $2.0, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   $5.0, %xmm14
    addsd   %xmm14, %xmm13
    movsd   $-1.0, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm13
    movsd   $6.0, %xmm14
    divsd   %xmm14, %xmm13       # stencil 3
    
    movsd   -208(%rbp), %xmm4
    mulsd   $0.1, %xmm4
    movsd   -192(%rbp), %xmm11
    mulsd   $0.6, %xmm11
    movsd   -200(%rbp), %xmm14
    mulsd   $0.3, %xmm14
    movsd   %xmm4, %xmm15
    addsd   %xmm11, %xmm15
    addsd   %xmm14, %xmm15       # sum_a
    
    movsd   %xmm4, %xmm11
    divsd   %xmm15, %xmm11       # w1
    
    movsd   -192(%rbp), %xmm4
    mulsd   $0.6, %xmm4
    divsd   %xmm15, %xmm4        # w2
    
    movsd   -200(%rbp), %xmm14
    mulsd   $0.3, %xmm14
    divsd   %xmm15, %xmm14       # w3
    
    xorpd   %xmm0, %xmm0
    mulsd   %xmm11, %xmm10
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm10
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm10       # r_right
    
    # Left reconstruction with d = (0.3, 0.6, 0.1)
    movsd   -184(%rbp), %xmm4
    mulsd   $0.3, %xmm4
    movsd   -192(%rbp), %xmm11
    mulsd   $0.6, %xmm11
    movsd   -200(%rbp), %xmm14
    mulsd   $0.1, %xmm14
    movsd   %xmm4, %xmm15
    addsd   %xmm11, %xmm15
    addsd   %xmm14, %xmm15       # sum_a
    
    movsd   %xmm4, %xmm11
    divsd   %xmm15, %xmm11       # w1
    
    movsd   -192(%rbp), %xmm4
    mulsd   $0.6, %xmm4
    divsd   %xmm15, %xmm4        # w2
    
    movsd   -200(%rbp), %xmm14
    mulsd   $0.1, %xmm14
    divsd   %xmm15, %xmm14       # w3
    
    movsd   -112(%rbp), %xmm5    # s0
    movsd   -120(%rbp), %xmm6    # s1
    movsd   -128(%rbp), %xmm7    # s2
    movsd   -136(%rbp), %xmm8    # s3
    movsd   -144(%rbp), %xmm9    # s4
    
    movsd   $-1.0, %xmm12
    mulsd   %xmm5, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   $5.0, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm7, %xmm13
    mulsd   $2.0, %xmm13
    addsd   %xmm13, %xmm12
    movsd   $6.0, %xmm13
    divsd   %xmm13, %xmm12       # stencil 1
    
    movsd   %xmm6, %xmm13
    mulsd   $2.0, %xmm13
    movsd   %xmm7, %xmm14
    mulsd   $5.0, %xmm14
    addsd   %xmm14, %xmm13
    movsd   $-1.0, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13
    movsd   $6.0, %xmm14
    divsd   %xmm14, %xmm13       # stencil 2
    
    movsd   %xmm7, %xmm14
    mulsd   $11.0, %xmm14
    movsd   $-7.0, %xmm2
    mulsd   %xmm8, %xmm2
    addsd   %xmm2, %xmm14
    movsd   %xmm9, %xmm2
    mulsd   $2.0, %xmm2
    addsd   %xmm2, %xmm14
    movsd   $6.0, %xmm2
    divsd   %xmm2, %xmm14        # stencil 3
    
    mulsd   %xmm11, %xmm12
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm14, %xmm14
    movsd   $0.0, %xmm2
    # This code is getting too long; I need to simplify
    
    inc     %r11
    jmp     .loop_vars
    
.end_vars:
    inc     %r10
    jmp     .loop_faces
    
.end_faces:
    
    # Step 3-4: Riemann solver and artificial viscosity
    xor     %r10, %r10           # f = 0
    
.loop_riemann:
    cmp     %r12, %r10
    jg      .end_riemann
    
    # Get left state from right[f-1] and right state from left[f]
    # Compute fluxes...
    
    inc     %r10
    jmp     .loop_riemann
    
.end_riemann:
    
    add     $208, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.get_cell_p:
    # Input: rax = cell index i
    # Output: xmm5 = p[i]
    add     $4, %rax
    imul    $56, %rax            # 7*8 bytes per cell
    add     %r13, %rax
    movsd   40(%rax), %xmm5      # pressure at offset 5*8
    ret

.get_cell_gamma:
    # Input: rax = cell index i
    # Output: xmm6 = gamma[i]
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   48(%rax), %xmm6      # gamma at offset 6*8
    ret

.get_cell_u:
    # Input: rax = cell index i
    # Output: xmm10 = u[i]
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    movsd   8(%rax), %xmm10      # u at offset 1*8
    ret

.get_cell_var:
    # Input: rax = cell index i, r11 = variable k
    # Output: xmm5 = var[i*7 + k]
    add     $4, %rax
    imul    $56, %rax
    add     %r13, %rax
    mov     %r11, %rcx
    imul    $8, %rcx
    movsd   (%rax, %rcx), %xmm5
    ret

.abs_mask:
    .quad   0x7fffffffffffffff
