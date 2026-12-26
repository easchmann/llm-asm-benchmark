.globl spark_rkupdate
.text
spark_rkupdate:
    push %rbp
    mov %rsp, %rbp
    sub $288, %rsp
    
    test %edi, %edi
    jle .Lend
    
    // Store parameters on stack
    movsd %xmm0, (%rsp)          // dt at 0
    movsd %xmm1, 8(%rsp)         // dx at 8
    movsd %xmm2, 16(%rsp)        // c1 at 16
    movsd %xmm3, 24(%rsp)        // c2 at 24
    movsd %xmm4, 32(%rsp)        // c3 at 32
    movsd %xmm5, 40(%rsp)        // smalldens at 40
    movsd %xmm6, 48(%rsp)        // smalle at 48
    
    // Compute c3 * dt / dx
    movsd (%rsp), %xmm0          // dt
    movsd 8(%rsp), %xmm1         // dx
    divsd %xmm1, %xmm0           // dt / dx
    movsd 32(%rsp), %xmm1        // c3
    mulsd %xmm1, %xmm0           // c3 * dt / dx
    movsd %xmm0, 56(%rsp)        // store factor at 56
    
    xor %r8, %r8                 // i = 0
    
.Lloop:
    cmp %r8, %rdi
    jge .Lend
    
    mov %r8, %r9
    imul $48, %r9                // 6 * 8 = 48
    
    mov %r8, %r10
    imul $40, %r10               // 5 * 8 = 40
    
    // Load s0 and compute conserved values
    movsd (%rsi, %r9), %xmm0     // s0[0] = density
    movsd 8(%rsi, %r9), %xmm1    // s0[1] = vx
    movsd 16(%rsi, %r9), %xmm2   // s0[2] = vy
    movsd 24(%rsi, %r9), %xmm3   // s0[3] = vz
    movsd 32(%rsi, %r9), %xmm4   // s0[4] = etotal
    
    movsd %xmm0, 64(%rsp)        // mass_s0
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5           // dens * vx
    movsd %xmm5, 72(%rsp)        // momx_s0
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5           // dens * vy
    movsd %xmm5, 80(%rsp)        // momy_s0
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5           // dens * vz
    movsd %xmm5, 88(%rsp)        // momz_s0
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5           // dens * etotal
    movsd %xmm5, 96(%rsp)        // energy_s0
    
    // Load s and compute conserved values
    movsd (%rdx, %r9), %xmm0     // s[0] = density
    movsd 8(%rdx, %r9), %xmm1    // s[1] = vx
    movsd 16(%rdx, %r9), %xmm2   // s[2] = vy
    movsd 24(%rdx, %r9), %xmm3   // s[3] = vz
    movsd 32(%rdx, %r9), %xmm4   // s[4] = etotal
    
    movsd %xmm0, 104(%rsp)       // mass_s
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm5, 112(%rsp)       // momx_s
    movsd %xmm0, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, 120(%rsp)       // momy_s
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5
    movsd %xmm5, 128(%rsp)       // momz_s
    movsd %xmm0, %xmm5
    mulsd %xmm4, %xmm5
    movsd %xmm5, 136(%rsp)       // energy_s
    
    // Load flux_left
    movsd (%rcx, %r10), %xmm0    // flux_left[0]
    movsd 8(%rcx, %r10), %xmm1   // flux_left[1]
    movsd 16(%rcx, %r10), %xmm2  // flux_left[2]
    movsd 24(%rcx, %r10), %xmm3  // flux_left[3]
    movsd 32(%rcx, %r10), %xmm4  // flux_left[4]
    movsd %xmm0, 144(%rsp)
    movsd %xmm1, 152(%rsp)
    movsd %xmm2, 160(%rsp)
    movsd %xmm3, 168(%rsp)
    movsd %xmm4, 176(%rsp)
    
    // Load flux_right
    add $40, %r10
    movsd (%rcx, %r10), %xmm0
    movsd 8(%rcx, %r10), %xmm1
    movsd 16(%rcx, %r10), %xmm2
    movsd 24(%rcx, %r10), %xmm3
    movsd 32(%rcx, %r10), %xmm4
    movsd %xmm0, 184(%rsp)
    movsd %xmm1, 192(%rsp)
    movsd %xmm2, 200(%rsp)
    movsd %xmm3, 208(%rsp)
    movsd %xmm4, 216(%rsp)
    
    // Compute mass_new = c1*mass_s0 + c2*mass_s - factor*(flux_r[0] - flux_l[0])
    movsd 16(%rsp), %xmm0        // c1
    mulsd 64(%rsp), %xmm0        // c1 * mass_s0
    movsd 24(%rsp), %xmm1        // c2
    mulsd 104(%rsp), %xmm1       // c2 * mass_s
    addsd %xmm1, %xmm0
    movsd 184(%rsp), %xmm1       // flux_r[0]
    subsd 144(%rsp), %xmm1       // flux_r[0] - flux_l[0]
    mulsd 56(%rsp), %xmm1        // multiply by factor
    subsd %xmm1, %xmm0
    maxsd 40(%rsp), %xmm0        // clamp to smalldens
    movsd %xmm0, 224(%rsp)       // store mass_new
    
    // Compute momx_new
    movsd 16(%rsp), %xmm0        // c1
    mulsd 72(%rsp), %xmm0        // c1 * momx_s0
    movsd 24(%rsp), %xmm1        // c2
    mulsd 112(%rsp), %xmm1       // c2 * momx_s
    addsd %xmm1, %xmm0
    movsd 192(%rsp), %xmm1       // flux_r[1]
    subsd 152(%rsp), %xmm1       // flux_r[1] - flux_l[1]
    mulsd 56(%rsp), %xmm1        // multiply by factor
    subsd %xmm1, %xmm0
    divsd 224(%rsp), %xmm0       // divide by mass_new
    movsd %xmm0, 232(%rsp)       // store vx
    
    // Compute momy_new
    movsd 16(%rsp), %xmm0        // c1
    mulsd 80(%rsp), %xmm0        // c1 * momy_s0
    movsd 24(%rsp), %xmm1        // c2
    mulsd 120(%rsp), %xmm1       // c2 * momy_s
    addsd %xmm1, %xmm0
    movsd 200(%rsp), %xmm1       // flux_r[2]
    subsd 160(%rsp), %xmm1       // flux_r[2] - flux_l[2]
    mulsd 56(%rsp), %xmm1        // multiply by factor
    subsd %xmm1, %xmm0
    divsd 224(%rsp), %xmm0       // divide by mass_new
    movsd %xmm0, 240(%rsp)       // store vy
    
    // Compute momz_new
    movsd 16(%rsp), %xmm0        // c1
    mulsd 88(%rsp), %xmm0        // c1 * momz_s0
    movsd 24(%rsp), %xmm1        // c2
    mulsd 128(%rsp), %xmm1       // c2 * momz_s
    addsd %xmm1, %xmm0
    movsd 208(%rsp), %xmm1       // flux_r[3]
    subsd 168(%rsp), %xmm1       // flux_r[3] - flux_l[3]
    mulsd 56(%rsp), %xmm1        // multiply by factor
    subsd %xmm1, %xmm0
    divsd 224(%rsp), %xmm0       // divide by mass_new
    movsd %xmm0, 248(%rsp)       // store vz
    
    // Compute energy_new
    movsd 16(%rsp), %xmm0        // c1
    mulsd 96(%rsp), %xmm0        // c1 * energy_s0
    movsd 24(%rsp), %xmm1        // c2
    mulsd 136(%rsp), %xmm1       // c2 * energy_s
    addsd %xmm1, %xmm0
    movsd 216(%rsp), %xmm1       // flux_r[4]
    subsd 176(%rsp), %xmm1       // flux_r[4] - flux_l[4]
    mulsd 56(%rsp), %xmm1        // multiply by factor
    subsd %xmm1, %xmm0
    divsd 224(%rsp), %xmm0       // divide by mass_new
    maxsd 48(%rsp), %xmm0        // clamp to smalle
    movsd %xmm0, 256(%rsp)       // store etotal
    
    // Compute kinetic energy: 0.5*(vx^2 + vy^2 + vz^2)
    movsd 232(%rsp), %xmm0       // vx
    mulsd %xmm0, %xmm0           // vx^2
    movsd 240(%rsp), %xmm1       // vy
    mulsd %xmm1, %xmm1           // vy^2
    addsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm1       // vz
    mulsd %xmm1, %xmm1           // vz^2
    addsd %xmm1, %xmm0
    movsd .Lhalf(%rip), %xmm1
    mulsd %xmm1, %xmm0           // 0.5*|v|^2
    
    // Internal energy = etotal - kinetic
    movsd 256(%rsp), %xmm1       // etotal
    subsd %xmm0, %xmm1
    maxsd 48(%rsp), %xmm1        // clamp to smalle
    movsd %xmm1, 264(%rsp)       // store einternal
    
    // Store results in s
    mov %r8, %r9
    imul $48, %r9
    
    movsd 224(%rsp), %xmm0
    movsd %xmm0, (%rdx, %r9)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 8(%rdx, %r9)
    movsd 240(%rsp), %xmm0
    movsd %xmm0, 16(%rdx, %r9)
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 24(%rdx, %r9)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 32(%rdx, %r9)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 40(%rdx, %r9)
    
    inc %r8
    jmp .Lloop
    
.Lend:
    add $288, %rsp
    pop %rbp
    ret

.section .rodata
.Lhalf:
    .double 0.5
