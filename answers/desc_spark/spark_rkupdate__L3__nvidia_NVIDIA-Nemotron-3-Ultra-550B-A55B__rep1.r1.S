.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    // Arguments (System V AMD64 ABI):
    // %rdi = n (long)
    // %rsi = s0 (const double*)
    // %rdx = s (double*)
    // %rcx = flux (const double*)
    // %xmm0 = dt
    // %xmm1 = dx
    // %xmm2 = c1
    // %xmm3 = c2
    // %xmm4 = c3
    // %xmm5 = smalldens
    // %xmm6 = smalle

    // Compute factor = c3 * dt / dx
    movapd  %xmm4, %xmm7          // %xmm7 = c3
    mulsd   %xmm0, %xmm7          // %xmm7 = c3 * dt
    divsd   %xmm1, %xmm7          // %xmm7 = factor

    // Copy constants to registers that survive the loop
    movapd  %xmm2, %xmm8          // %xmm8 = c1
    movapd  %xmm3, %xmm9          // %xmm9 = c2
    movapd  %xmm5, %xmm10         // %xmm10 = smalldens
    movapd  %xmm6, %xmm11         // %xmm11 = smalle

    // Constant 0.5 in %xmm12
    movq    $0x3FE0000000000000, %rax
    movq    %rax, %xmm12

    // Flux pointers: %r10 = flux_left (face i), %r11 = flux_right (face i+1)
    mov     %rcx, %r10
    lea     40(%rcx), %r11        // 5 doubles * 8 bytes = 40

    // Loop counter
    mov     %rdi, %r9             // %r9 = n
    test    %r9, %r9
    jz      .Lend

.Lloop:
    // Load s0 for cell i (first 5 doubles: rho, vx, vy, vz, etot)
    movsd   (%rsi), %xmm0         // rho0
    movsd   8(%rsi), %xmm1        // vx0
    movsd   16(%rsi), %xmm2       // vy0
    movsd   24(%rsi), %xmm3       // vz0
    movsd   32(%rsi), %xmm4       // etot0

    // Conserved from s0: mass0, momx0, momy0, momz0, energy0
    // mass0 = rho0 (already in %xmm0)
    movapd  %xmm0, %xmm1
    mulsd   8(%rsi), %xmm1        // momx0 = rho0 * vx0
    movapd  %xmm0, %xmm2
    mulsd   16(%rsi), %xmm2       // momy0 = rho0 * vy0
    movapd  %xmm0, %xmm3
    mulsd   24(%rsi), %xmm3       // momz0 = rho0 * vz0
    movapd  %xmm0, %xmm4
    mulsd   32(%rsi), %xmm4       // energy0 = rho0 * etot0

    // Load s for cell i (first 5 doubles)
    movsd   (%rdx), %xmm5         // rho
    movsd   8(%rdx), %xmm6        // vx
    movsd   16(%rdx), %xmm13      // vy
    movsd   24(%rdx), %xmm14      // vz
    movsd   32(%rdx), %xmm15      // etot

    // Conserved from s: mass, momx, momy, momz, energy
    // mass = rho (in %xmm5)
    movapd  %xmm5, %xmm6
    mulsd   8(%rdx), %xmm6        // momx = rho * vx
    movapd  %xmm5, %xmm13
    mulsd   16(%rdx), %xmm13      // momy = rho * vy
    movapd  %xmm5, %xmm14
    mulsd   24(%rdx), %xmm14      // momz = rho * vz
    movapd  %xmm5, %xmm15
    mulsd   32(%rdx), %xmm15      // energy = rho * etot

    // Now conserved0 in %xmm0-%xmm4, conserved in %xmm5, %xmm6, %xmm13, %xmm14, %xmm15
    // Constants: %xmm7=factor, %xmm8=c1, %xmm9=c2, %xmm10=smalldens, %xmm11=smalle, %xmm12=0.5

    // Combine conserved values: c1*conserved0 + c2*conserved
    // Mass
    mulsd   %xmm8, %xmm0          // c1 * mass0
    mulsd   %xmm9, %xmm5          // c2 * mass
    addsd   %xmm5, %xmm0          // %xmm0 = c1*mass0 + c2*mass
    
    // X-momentum
    mulsd   %xmm8, %xmm1          // c1 * momx0
    mulsd   %xmm9, %xmm6          // c2 * momx
    addsd   %xmm6, %xmm1          // %xmm1 = c1*momx0 + c2*momx
    
    // Y-momentum
    mulsd   %xmm8, %xmm2          // c1 * momy0
    mulsd   %xmm9, %xmm13         // c2 * momy
    addsd   %xmm13, %xmm2         // %xmm2 = c1*momy0 + c2*momy
    
    // Z-momentum
    mulsd   %xmm8, %xmm3          // c1 * momz0
    mulsd   %xmm9, %xmm14         // c2 * momz
    addsd   %xmm14, %xmm3         // %xmm3 = c1*momz0 + c2*momz
    
    // Energy
    mulsd   %xmm8, %xmm4          // c1 * energy0
    mulsd   %xmm9, %xmm15         // c2 * energy
    addsd   %xmm15, %xmm4         // %xmm4 = c1*energy0 + c2*energy

    // Subtract flux differences: - factor * (flux_right - flux_left)
    // Mass
    movsd   (%r10), %xmm5         // flux_left_mass
    movsd   (%r11), %xmm6         // flux_right_mass
    subsd   %xmm5, %xmm6          // flux_diff_mass
    mulsd   %xmm7, %xmm6          // factor * flux_diff_mass
    subsd   %xmm6, %xmm0          // %xmm0 = new_mass
    maxsd   %xmm10, %xmm0         // %xmm0 = new_rho = max(new_mass, smalldens)

    // X-momentum
    movsd   8(%r10), %xmm5        // flux_left_momx
    movsd   8(%r11), %xmm6        // flux_right_momx
    subsd   %xmm5, %xmm6
    mulsd   %xmm7, %xmm6
    subsd   %xmm6, %xmm1          // %xmm1 = new_momx
    divsd   %xmm0, %xmm1          // %xmm1 = new_vx

    // Y-momentum
    movsd   16(%r10), %xmm5       // flux_left_momy
    movsd   16(%r11), %xmm6       // flux_right_momy
    subsd   %xmm5, %xmm6
    mulsd   %xmm7, %xmm6
    subsd   %xmm6, %xmm2          // %xmm2 = new_momy
    divsd   %xmm0, %xmm2          // %xmm2 = new_vy

    // Z-momentum
    movsd   24(%r10), %xmm5       // flux_left_momz
    movsd   24(%r11), %xmm6       // flux_right_momz
    subsd   %xmm5, %xmm6
    mulsd   %xmm7, %xmm6
    subsd   %xmm6, %xmm3          // %xmm3 = new_momz
    divsd   %xmm0, %xmm3          // %xmm3 = new_vz

    // Energy
    movsd   32(%r10), %xmm5       // flux_left_energy
    movsd   32(%r11), %xmm6       // flux_right_energy
    subsd   %xmm5, %xmm6
    mulsd   %xmm7, %xmm6
    subsd   %xmm6, %xmm4          // %xmm4 = new_energy
    divsd   %xmm0, %xmm4          // new_etot = new_energy / new_rho
    maxsd   %xmm11, %xmm4         // %xmm4 = max(new_etot, smalle)

    // Internal energy: new_eint = new_etot - 0.5*(vx^2+vy^2+vz^2)
    movapd  %xmm1, %xmm5
    mulsd   %xmm5, %xmm5          // vx^2
    movapd  %xmm2, %xmm6
    mulsd   %xmm6, %xmm6          // vy^2
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6          // vz^2
    addsd   %xmm6, %xmm5
    mulsd   %xmm12, %xmm5         // 0.5 * sum
    movapd  %xmm4, %xmm6
    subsd   %xmm5, %xmm6          // %xmm6 = new_eint
    maxsd   %xmm11, %xmm6         // max with smalle

    // Store updated state to s
    movsd   %xmm0, (%rdx)
    movsd   %xmm1, 8(%rdx)
    movsd   %xmm2, 16(%rdx)
    movsd   %xmm3, 24(%rdx)
    movsd   %xmm4, 32(%rdx)
    movsd   %xmm6, 40(%rdx)

    // Advance pointers to next cell
    addq    $48, %rsi             // s0 += 6*8
    addq    $48, %rdx             // s  += 6*8
    addq    $40, %r10             // flux_left  += 5*8
    addq    $40, %r11             // flux_right += 5*8

    decq    %r9
    jnz     .Lloop

.Lend:
    ret

.size spark_rkupdate, .-spark_rkupdate
