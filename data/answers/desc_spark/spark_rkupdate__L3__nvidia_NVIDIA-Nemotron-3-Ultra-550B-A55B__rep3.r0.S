.section .rodata
half:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    // Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments per System V AMD64 ABI:
    // %rdi = n (long)
    // %rsi = s0 (const double*)
    // %rdx = s (double*)
    // %rcx = flux (const double*)
    // %xmm0 = dt (double)
    // %xmm1 = dx (double)
    // %xmm2 = c1 (double)
    // %xmm3 = c2 (double)
    // %xmm4 = c3 (double)
    // %xmm5 = smalldens (double)
    // %xmm6 = smalle (double)

    // Move constants to high registers (xmm10-xmm15 are caller-saved)
    movapd  %xmm2, %xmm10      // c1
    movapd  %xmm3, %xmm11      // c2
    movapd  %xmm4, %xmm12      // c3
    movapd  %xmm5, %xmm13      // smalldens
    movapd  %xmm6, %xmm14      // smalle

    // Compute factor = c3 * dt / dx
    mulsd   %xmm0, %xmm12      // c3 * dt
    divsd   %xmm1, %xmm12      // factor = c3 * dt / dx

    // Load 0.5 constant
    movsd   half(%rip), %xmm15

    // Set up pointers
    movq    %rdi, %rbx         // loop counter n
    movq    %rsi, %r12         // s0 pointer
    movq    %rdx, %r13         // s pointer
    movq    %rcx, %r14         // flux_left pointer
    leaq    40(%rcx), %r15     // flux_right pointer (flux + 5*8)

    testq   %rbx, %rbx
    jz      .Ldone

.Lloop:
    // Load s0 values (6 doubles per cell)
    movsd   (%r12), %xmm0          // mass0
    movsd   8(%r12), %xmm1         // vx0
    movsd   16(%r12), %xmm2        // vy0
    movsd   24(%r12), %xmm3        // vz0
    movsd   32(%r12), %xmm4        // energy0_per_mass

    // Load s values
    movsd   (%r13), %xmm5          // mass
    movsd   8(%r13), %xmm6         // vx
    movsd   16(%r13), %xmm7        // vy
    movsd   24(%r13), %xmm8        // vz
    movsd   32(%r13), %xmm9        // energy_per_mass

    // Compute conserved from s0: mass0 * velocities
    mulsd   %xmm0, %xmm1           // momx0 = mass0 * vx0
    mulsd   %xmm0, %xmm2           // momy0 = mass0 * vy0
    mulsd   %xmm0, %xmm3           // momz0 = mass0 * vz0
    mulsd   %xmm0, %xmm4           // energy0 = mass0 * energy0_per_mass

    // Compute conserved from s: mass * velocities
    mulsd   %xmm5, %xmm6           // momx = mass * vx
    mulsd   %xmm5, %xmm7           // momy = mass * vy
    mulsd   %xmm5, %xmm8           // momz = mass * vz
    mulsd   %xmm5, %xmm9           // energy = mass * energy_per_mass

    // Combine: c1 * s0_conserved + c2 * s_conserved
    mulsd   %xmm10, %xmm0          // c1 * mass0
    mulsd   %xmm10, %xmm1          // c1 * momx0
    mulsd   %xmm10, %xmm2          // c1 * momy0
    mulsd   %xmm10, %xmm3          // c1 * momz0
    mulsd   %xmm10, %xmm4          // c1 * energy0

    mulsd   %xmm11, %xmm5          // c2 * mass
    mulsd   %xmm11, %xmm6          // c2 * momx
    mulsd   %xmm11, %xmm7          // c2 * momy
    mulsd   %xmm11, %xmm8          // c2 * momz
    mulsd   %xmm11, %xmm9          // c2 * energy

    addsd   %xmm5, %xmm0           // new_mass_before_flux
    addsd   %xmm6, %xmm1           // new_momx_before_flux
    addsd   %xmm7, %xmm2           // new_momy_before_flux
    addsd   %xmm8, %xmm3           // new_momz_before_flux
    addsd   %xmm9, %xmm4           // new_energy_before_flux

    // Flux differences: flux_right - flux_left, multiplied by factor, subtracted
    // Mass flux
    movsd   (%r15), %xmm5
    subsd   (%r14), %xmm5
    mulsd   %xmm12, %xmm5
    subsd   %xmm5, %xmm0

    // Momx flux
    movsd   8(%r15), %xmm5
    subsd   8(%r14), %xmm5
    mulsd   %xmm12, %xmm5
    subsd   %xmm5, %xmm1

    // Momy flux
    movsd   16(%r15), %xmm5
    subsd   16(%r14), %xmm5
    mulsd   %xmm12, %xmm5
    subsd   %xmm5, %xmm2

    // Momz flux
    movsd   24(%r15), %xmm5
    subsd   24(%r14), %xmm5
    mulsd   %xmm12, %xmm5
    subsd   %xmm5, %xmm3

    // Energy flux
    movsd   32(%r15), %xmm5
    subsd   32(%r14), %xmm5
    mulsd   %xmm12, %xmm5
    subsd   %xmm5, %xmm4

    // New density = max(new_mass, smalldens)
    maxsd   %xmm13, %xmm0

    // New velocities = momentum / density
    movapd  %xmm0, %xmm5
    divsd   %xmm5, %xmm1           // new_vx
    movapd  %xmm0, %xmm6
    divsd   %xmm6, %xmm2           // new_vy
    movapd  %xmm0, %xmm7
    divsd   %xmm7, %xmm3           // new_vz

    // New total energy per mass = energy / density
    movapd  %xmm0, %xmm8
    divsd   %xmm8, %xmm4
    // Clamp to smalle
    maxsd   %xmm14, %xmm4
    // Save new_total_energy_per_mass
    movapd  %xmm4, %xmm9

    // Velocity squared
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5           // vx^2
    movapd  %xmm2, %xmm6
    mulsd   %xmm2, %xmm6           // vy^2
    movapd  %xmm3, %xmm7
    mulsd   %xmm3, %xmm7           // vz^2
    addsd   %xmm6, %xmm5
    addsd   %xmm7, %xmm5           // vel_sq in xmm5

    // New internal energy = new_total - 0.5 * vel_sq
    mulsd   %xmm15, %xmm5
    subsd   %xmm5, %xmm4
    // Clamp to smalle
    maxsd   %xmm14, %xmm4

    // Store results to s
    movsd   %xmm0, (%r13)          // density
    movsd   %xmm1, 8(%r13)         // vx
    movsd   %xmm2, 16(%r13)        // vy
    movsd   %xmm3, 24(%r13)        // vz
    movsd   %xmm9, 32(%r13)        // total energy per mass
    movsd   %xmm4, 40(%r13)        // internal energy per mass

    // Advance pointers
    addq    $48, %r12              // s0 += 6*8
    addq    $48, %r13              // s  += 6*8
    addq    $40, %r14              // flux_left += 5*8
    addq    $40, %r15              // flux_right += 5*8

    decq    %rbx
    jnz     .Lloop

.Ldone:
    // Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_rkupdate, .-spark_rkupdate
