.section .rodata
half:
    .long 0x00000000
    .long 0x3FE00000          # double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    push    %rbx              # save callee-saved register

    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
    # xmm5 = smalldens, xmm6 = smalle

    divsd   %xmm1, %xmm0      # xmm0 = r = dt/dx
    mulsd   %xmm0, %xmm4      # xmm4 = c3 * r = c3r

    # Move constants to dedicated registers (xmm5-xmm10)
    movapd  %xmm5, %xmm8      # xmm8 = smalldens
    movapd  %xmm6, %xmm9      # xmm9 = smalle
    movapd  %xmm2, %xmm5      # xmm5 = c1
    movapd  %xmm3, %xmm6      # xmm6 = c2
    movapd  %xmm4, %xmm7      # xmm7 = c3r
    movsd   half(%rip), %xmm10# xmm10 = 0.5

    # Set up pointers
    mov     %rsi, %r8         # %r8 = s0 (current cell)
    mov     %rdx, %r9         # %r9 = s  (current cell)
    mov     %rcx, %r10        # %r10 = flux left face
    lea     40(%rcx), %r11    # %r11 = flux right face (flux + 5*8)

    mov     %rdi, %rbx        # %rbx = loop counter (n)

.loop:
    test    %rbx, %rbx
    jz      .end_loop

    # Load base densities a0 = s0[DENS], b0 = s[DENS]
    movsd   (%r8), %xmm11     # xmm11 = a0
    movsd   (%r9), %xmm12     # xmm12 = b0

    # --- Component 0 (density) ---
    movsd   (%r10), %xmm13    # fl0
    movsd   (%r11), %xmm14    # fr0
    subsd   %xmm13, %xmm14    # fr0 - fl0
    mulsd   %xmm7, %xmm14     # c3r * (fr0-fl0)
    movapd  %xmm11, %xmm15    # a0
    mulsd   %xmm5, %xmm15     # c1*a0
    movapd  %xmm12, %xmm0     # b0
    mulsd   %xmm6, %xmm0      # c2*b0
    addsd   %xmm15, %xmm0     # c1*a0 + c2*b0
    subsd   %xmm14, %xmm0     # u0
    # xmm0 = u0

    # --- Component 1 (x-momentum) ---
    movsd   8(%r8), %xmm13    # a1
    movsd   8(%r9), %xmm14    # b1
    mulsd   %xmm11, %xmm13    # a0*a1
    mulsd   %xmm12, %xmm14    # b0*b1
    mulsd   %xmm5, %xmm13     # c1*u0_1
    mulsd   %xmm6, %xmm14     # c2*us_1
    addsd   %xmm14, %xmm13    # c1*u0_1 + c2*us_1
    movsd   8(%r10), %xmm14   # fl1
    movsd   8(%r11), %xmm15   # fr1
    subsd   %xmm14, %xmm15    # fr1-fl1
    mulsd   %xmm7, %xmm15     # c3r*(fr1-fl1)
    subsd   %xmm15, %xmm13    # u1
    movapd  %xmm13, %xmm1     # xmm1 = u1

    # --- Component 2 (y-momentum) ---
    movsd   16(%r8), %xmm13   # a2
    movsd   16(%r9), %xmm14   # b2
    mulsd   %xmm11, %xmm13
    mulsd   %xmm12, %xmm14
    mulsd   %xmm5, %xmm13
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm13
    movsd   16(%r10), %xmm14
    movsd   16(%r11), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm2     # xmm2 = u2

    # --- Component 3 (z-momentum) ---
    movsd   24(%r8), %xmm13   # a3
    movsd   24(%r9), %xmm14   # b3
    mulsd   %xmm11, %xmm13
    mulsd   %xmm12, %xmm14
    mulsd   %xmm5, %xmm13
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm13
    movsd   24(%r10), %xmm14
    movsd   24(%r11), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm3     # xmm3 = u3

    # --- Component 4 (energy) ---
    movsd   32(%r8), %xmm13   # a4
    movsd   32(%r9), %xmm14   # b4
    mulsd   %xmm11, %xmm13
    mulsd   %xmm12, %xmm14
    mulsd   %xmm5, %xmm13
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm13
    movsd   32(%r10), %xmm14
    movsd   32(%r11), %xmm15
    subsd   %xmm14, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm13
    movapd  %xmm13, %xmm4     # xmm4 = u4

    # --- Primitive variable recovery ---
    # rho = max(u0, smalldens)
    movapd  %xmm0, %xmm13
    maxsd   %xmm8, %xmm13     # xmm13 = rho

    # velocities
    divsd   %xmm13, %xmm1     # vx = u1/rho
    divsd   %xmm13, %xmm2     # vy = u2/rho
    divsd   %xmm13, %xmm3     # vz = u3/rho

    # total energy per unit mass
    divsd   %xmm13, %xmm4     # e = u4/rho
    maxsd   %xmm9, %xmm4      # e = max(e, smalle)
    movapd  %xmm4, %xmm15     # save e in xmm15

    # internal energy: ei = e - 0.5*(vx^2+vy^2+vz^2)
    movapd  %xmm1, %xmm14
    mulsd   %xmm1, %xmm14     # vx^2
    movapd  %xmm2, %xmm0
    mulsd   %xmm2, %xmm0      # vy^2
    addsd   %xmm0, %xmm14
    movapd  %xmm3, %xmm0
    mulsd   %xmm3, %xmm0      # vz^2
    addsd   %xmm0, %xmm14     # sum of squares
    mulsd   %xmm10, %xmm14    # 0.5 * sum
    subsd   %xmm14, %xmm4     # ei = e - 0.5*sum
    maxsd   %xmm9, %xmm4      # ei = max(ei, smalle)

    # Store results back to s
    movsd   %xmm13, (%r9)     # rho
    movsd   %xmm1, 8(%r9)     # vx
    movsd   %xmm2, 16(%r9)    # vy
    movsd   %xmm3, 24(%r9)    # vz
    movsd   %xmm15, 32(%r9)   # e
    movsd   %xmm4, 40(%r9)    # ei

    # Advance pointers to next cell
    add     $48, %r8          # s0 += 6*8
    add     $48, %r9          # s  += 6*8
    add     $40, %r10         # flux left += 5*8
    add     $40, %r11         # flux right += 5*8

    dec     %rbx
    jnz     .loop

.end_loop:
    pop     %rbx
    ret

.size spark_rkupdate, .-spark_rkupdate
