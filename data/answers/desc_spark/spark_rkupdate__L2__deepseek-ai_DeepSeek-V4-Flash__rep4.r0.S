    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

// void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1, double c2, double c3, double smalldens, double smalle)
// Arguments:
//   rdi = n
//   rsi = s0
//   rdx = s
//   rcx = flux
//   xmm0 = dt
//   xmm1 = dx
//   xmm2 = c1
//   xmm3 = c2
//   xmm4 = c3
//   xmm5 = smalldens
//   xmm6 = smalle

spark_rkupdate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    // Precompute constants
    movsd   %xmm0, %xmm7           // dt
    movsd   %xmm1, %xmm8           // dx
    movsd   %xmm2, %xmm9           // c1
    movsd   %xmm3, %xmm10          // c2
    movsd   %xmm4, %xmm11          // c3
    movsd   %xmm5, %xmm12          // smalldens
    movsd   %xmm6, %xmm13          // smalle

    // theta = dt * c3
    mulsd   %xmm7, %xmm11          // xmm11 = theta

    // Precompute 1/dx
    movsd   %xmm8, %xmm14          // dx
    movsd   .Lone(%rip), %xmm15
    divsd   %xmm14, %xmm15         // xmm15 = 1/dx

    // Main loop over i from 0 to n-1
    xorl    %r8d, %r8d             // i = 0
    testq   %rdi, %rdi
    jle     .Lend_loop

.Lloop:
    // Compute indices
    leaq    (%r8,%r8,2), %r9       // 3*i
    leaq    (%r9,%r9,2), %r9       // 6*i (stride for s0/s)
    leaq    (%r8,%r8,2), %r10      // 3*i
    leaq    (%r10,%r10,2), %r10    // 6*i (same)

    // Load s0 values: rho0, vx0, vy0, vz0, q0, e0
    movapd  (%rsi,%r9,8), %xmm0    // xmm0 = [rho0, vx0]
    movapd  16(%rsi,%r9,8), %xmm1  // xmm1 = [vy0, vz0]
    movapd  32(%rsi,%r9,8), %xmm2  // xmm2 = [q0, e0]

    // Load s values: rho_s, vx_s, vy_s, vz_s, q_s, e_s
    movapd  (%rdx,%r10,8), %xmm3   // xmm3 = [rho_s, vx_s]
    movapd  16(%rdx,%r10,8), %xmm4 // xmm4 = [vy_s, vz_s]
    movapd  32(%rdx,%r10,8), %xmm5 // xmm5 = [q_s, e_s]

    // Compute U0 = a*U0
    // rho0' = c1*rho0, etc.
    movapd  %xmm9, %xmm6           // broadcast c1
    shufpd  $0, %xmm6, %xmm6
    // Actually we need scalar multiply
    movsd   %xmm9, %xmm6
    mulsd   %xmm0, %xmm6           // should be done per component
    // We'll do it component-wise later; for now load into registers

    // Compute terms with flux differences
    // Faces: left face = i, right face = i+1
    // F^- = flux[i] (mass, mx, my, mz, E)
    // F^+ = flux[i+1]
    leaq    (%r8,%r8,4), %r11      // 5*i
    movapd  (%rcx,%r11,8), %xmm6   // xmm6 = [F^- mass, F^- mx]
    movapd  16(%rcx,%r11,8), %xmm7 // xmm7 = [F^- my, F^- mz]
    movsd   32(%rcx,%r11,8), %xmm8 // xmm8 = F^- E

    leaq    5(,%r8,5), %r12        // 5*i+5
    movapd  (%rcx,%r12,8), %xmm14  // xmm14 = [F^+ mass, F^+ mx]
    movapd  16(%rcx,%r12,8), %xmm15// xmm15 = [F^+ my, F^+ mz]
    movsd   32(%rcx,%r12,8), %xmm13// xmm13 = F^+ E

    // Compute DF = (F^+ - F^-)/dx
    subpd   %xmm6, %xmm14          // d mass, d mx
    subpd   %xmm7, %xmm15          // d my, d mz
    movsd   %xmm8, %xmm6
    movsd   %xmm13, %xmm7
    subsd   %xmm6, %xmm7           // d E
    mulsd   %xmm15, %xmm14         // multiply by 1/dx (but need scalar)
    // We'll do: multiply each by 1/dx
    movsd   %xmm14, %xmm6
    movsd   %xmm14, %xmm7          // duplicate
    unpcklpd %xmm6, %xmm7
    // Actually better to unpack into scalars

    // Let's do scalar approach for simplicity, using xmm0-xmm5 as work regs
    // We have:
    //   DF_mass = (F+_mass - F-_mass)/dx
    //   DF_mx   = (F+_mx - F-_mx)/dx ...
    // We'll compute in double precision.

    // Extract from packed: use movsd and movhpd
    movsd   0(%rcx,%r11,8), %xmm0   // F-_mass
    movhpd  8(%rcx,%r11,8), %xmm0   // F-_mx
    movsd   16(%rcx,%r11,8), %xmm1  // F-_my
    movhpd  24(%rcx,%r11,8), %xmm1  // F-_mz
    movsd   32(%rcx,%r11,8), %xmm2  // F-_E

    movsd   0(%rcx,%r12,8), %xmm3   // F+_mass
    movhpd  8(%rcx,%r12,8), %xmm3   // F+_mx
    movsd   16(%rcx,%r12,8), %xmm4  // F+_my
    movhpd  24(%rcx,%r12,8), %xmm4  // F+_mz
    movsd   32(%rcx,%r12,8), %xmm5  // F+_E

    // Compute differences and scale by 1/dx
    subpd   %xmm0, %xmm3           // d mass, d mx
    subpd   %xmm1, %xmm4           // d my, d mz
    subsd   %xmm2, %xmm5           // d E
    // scale: multiply by 1/dx
    mulsd   %xmm15, %xmm3
    mulsd   %xmm15, %xmm4
    mulsd   %xmm15, %xmm5

    // Now we have DF in xmm3 (mass,mx), xmm4 (my,mz), xmm5 (E)

    // Compute U = a*U0 + b*Us - theta*DF
    // rho = c1*rho0 + c2*rho_s - theta*DF_mass
    // mvx = c1*rho0*vx0 + c2*rho_s*vx_s - theta*DF_mx
    // ... but we need rho0*vx0 etc. from s0.
    // Better: load original s0 components again.

    // Reload s0 (since xmm0-5 were used)
    movapd  (%rsi,%r9,8), %xmm0   // [rho0, vx0]
    movapd  16(%rsi,%r9,8), %xmm1 // [vy0, vz0]
    movsd   32(%rsi,%r9,8), %xmm2 // q0

    // Also reload s
    movapd  (%rdx,%r10,8), %xmm6  // [rho_s, vx_s]
    movapd  16(%rdx,%r10,8), %xmm7// [vy_s, vz_s]
    movsd   32(%rdx,%r10,8), %xmm8// q_s

    // Compute rho~ = c1*rho0 + c2*rho_s - theta*DF_mass
    movsd   %xmm9, %xmm14         // c1
    mulsd   %xmm0, %xmm14         // c1*rho0
    movsd   %xmm10, %xmm13        // c2
    mulsd   %xmm6, %xmm13         // c2*rho_s
    addsd   %xmm14, %xmm13
    movsd   %xmm3, %xmm14         // DF_mass
    mulsd   %xmm11, %xmm14        // theta*DF_mass
    subsd   %xmm14, %xmm13        // rho~
    // clamp: rho+ = max(rho~, smalldens)
    maxsd   %xmm12, %xmm13        // rho+

    // Compute mvx~ = c1*rho0*vx0 + c2*rho_s*vx_s - theta*DF_mx
    movsd   8(%rsi,%r9,8), %xmm14 // vx0
    movsd   %xmm9, %xmm15
    mulsd   %xmm0, %xmm15         // c1*rho0
    mulsd   %xmm14, %xmm15        // c1*rho0*vx0
    movsd   8(%rdx,%r10,8), %xmm14// vx_s
    movsd   %xmm10, %xmm13        // c2
    mulsd   %xmm6, %xmm13         // c2*rho_s
    mulsd   %xmm14, %xmm13        // c2*rho_s*vx_s
    addsd   %xmm15, %xmm13
    movsd   %xmm3+8, %xmm14       // DF_mx (from high part of xmm3)
    mulsd   %xmm11, %xmm14        // theta*DF_mx
    subsd   %xmm14, %xmm13        // mvx~
    // ux+ = mvx~/rho+
    divsd   %xmm13, %xmm13        // wait, that's wrong. Need /rho+
    divsd   %xmm13, %xmm13        // placeholder

    // This is getting messy. Better to use scalar approach entirely.
    // Let's rewrite with scalar registers and clean flow.

    // Restart: use xmm0..xmm13 as scratch, keep theta in xmm11, smalldens in xmm12, smalle in xmm13.

    // Per-cell computation:
    // Load s0
    movsd   (%rsi,%r9,8), %xmm0   // rho0
    movsd   8(%rsi,%r9,8), %xmm1  // vx0
    movsd   16(%rsi,%r9,8), %xmm2 // vy0
    movsd   24(%rsi,%r9,8), %xmm3 // vz0
    movsd   32(%rsi,%r9,8), %xmm4 // q0

    // Load s
    movsd   (%rdx,%r10,8), %xmm5  // rho_s
    movsd   8(%rdx,%r10,8), %xmm6 // vx_s
    movsd   16(%rdx,%r10,8), %xmm7// vy_s
    movsd   24(%rdx,%r10,8), %xmm8// vz_s
    movsd   32(%rdx,%r10,8), %xmm9// q_s

    // Load flux left (i)
    movsd   (%rcx,%r11,8), %xmm10 // F-_mass
    movsd   8(%rcx,%r11,8), %xmm14 // F-_mx
    movsd   16(%rcx,%r11,8), %xmm15// F-_my
    movsd   24(%rcx,%r11,8), %xmm1 // F-_mz
    movsd   32(%rcx,%r11,8), %xmm2 // F-_E

    // Load flux right (i+1)
    leaq    (%r8,%r8,4), %r12     // 5*i
    addq    $5, %r12              // 5*i+5
    movsd   (%rcx,%r12,8), %xmm3  // F+_mass
    movsd   8(%rcx,%r12,8), %xmm4 // F+_mx
    movsd   16(%rcx,%r12,8), %xmm6// F+_my
    movsd   24(%rcx,%r12,8), %xmm7// F+_mz
    movsd   32(%rcx,%r12,8), %xmm8// F+_E

    // Compute DF_mass
    subsd   %xmm10, %xmm3
    mulsd   %xmm15, %xmm3         // (F+_mass-F-_mass)/dx
    // Note: xmm15 currently holds 1/dx

    // Compute DF_mx
    subsd   %xmm14, %xmm4
    mulsd   %xmm15, %xmm4

    // Compute DF_my
    subsd   %xmm15, %xmm6         // wrong, we need to subtract the my values
    // fix: restore xmm6 etc. Use separate registers.
    // We'll just redo with proper registers.

    // Let's carefully rewrite with named registers for clarity:
    // Use: xmm0=rho0, xmm1=vx0, xmm2=vy0, xmm3=vz0, xmm4=q0
    //      xmm5=rho_s, xmm6=vx_s, xmm7=vy_s, xmm8=vz_s, xmm9=q_s
    //      xmm10=F-_mass, xmm11=F-_mx, xmm12=F-_my, xmm13=F-_mz, xmm14=F-_E
    //      xmm15=1/dx

    // Reload properly
    movsd   (%rsi,%r9,8), %xmm0
    movsd   8(%rsi,%r9,8), %xmm1
    movsd   16(%rsi,%r9,8), %xmm2
    movsd   24(%rsi,%r9,8), %xmm3
    movsd   32(%rsi,%r9,8), %xmm4

    movsd   (%rdx,%r10,8), %xmm5
    movsd   8(%rdx,%r10,8), %xmm6
    movsd   16(%rdx,%r10,8), %xmm7
    movsd   24(%rdx,%r10,8), %xmm8
    movsd   32(%rdx,%r10,8), %xmm9

    movsd   (%rcx,%r11,8), %xmm10  // F-_mass
    movsd   8(%rcx,%r11,8), %xmm11  // F-_mx
    movsd   16(%rcx,%r11,8), %xmm12 // F-_my
    movsd   24(%rcx,%r11,8), %xmm13 // F-_mz
    movsd   32(%rcx,%r11,8), %xmm14 // F-_E

    leaq    (%r8,%r8,4), %r12
    addq    $5, %r12
    movsd   (%rcx,%r12,8), %xmm0   // F+_mass (reuse)
    movsd   8(%rcx,%r12,8), %xmm1  // F+_mx
    movsd   16(%rcx,%r12,8), %xmm2 // F+_my
    movsd   24(%rcx,%r12,8), %xmm3 // F+_mz
    movsd   32(%rcx,%r12,8), %xmm4 // F+_E

    // Compute DF = (F+ - F-)/dx
    subsd   %xmm10, %xmm0   // DF_mass
    subsd   %xmm11, %xmm1   // DF_mx
    subsd   %xmm12, %xmm2   // DF_my
    subsd   %xmm13, %xmm3   // DF_mz
    subsd   %xmm14, %xmm4   // DF_E
    mulsd   %xmm15, %xmm0
    mulsd   %xmm15, %xmm1
    mulsd   %xmm15, %xmm2
    mulsd   %xmm15, %xmm3
    mulsd   %xmm15, %xmm4

    // Now compute U = c1*U0 + c2*Us - theta*DF
    // rho~
    movsd   %xmm9, %xmm10    // c1 (from earlier, but let's reload)
    // Actually we have c1 in stack? No, we stored as scalar. Let's reload.
    // We'll store constants in callee-saved registers.

    // Let's use callee-saved for constants: r12 = n, r13 = c1, r14 = c2, r15 = theta, etc.
    // But we already used r8 for i. We'll manage.

    // Precompute constants in registers:
    // xmm8 = c1, xmm9 = c2, xmm10 = theta, xmm11 = smalldens, xmm12 = smalle
    // xmm13 = 1/dx, xmm14 = dt, xmm15 = dx

    // So far we have:
    // xmm0=DF_mass, xmm1=DF_mx, xmm2=DF_my, xmm3=DF_mz, xmm4=DF_E

    // Compute rho~ = c1*rho0 + c2*rho_s - theta*DF_mass
    movsd   %xmm8, %xmm14  // c1
    mulsd   %xmm0, %xmm14  // wait, need rho0 not DF
    // reload rho0 from before? But we overwrote xmm0 with DF_mass.
    // We need to keep original values. Let's use stack for temporaries.

    // This is getting out of hand. Let's restructure with dedicated registers.

    // Final approach: Use scalar registers xmm0-xmm15 carefully.
    // We'll keep:
    //   xmm8 = c1
    //   xmm9 = c2
    //   xmm10 = theta
    //   xmm11 = smalldens
    //   xmm12 = smalle
    //   xmm13 = 1/dx

    // Load original values into registers we won't clobber.

    .Lloop_fixed:
    // Compute pointer offsets
    movq    %rdi, %r12          // save n
    movq    %rsi, %r13          // save s0
    movq    %rdx, %r14          // save s
    movq    %rcx, %r15          // save flux

    // Loop counter in r8d, so we can use r9-r11 as temp.

    // Per iteration:
    // Load s0
    movapd  (%r13,%r9,8), %xmm0 // [rho0, vx0]
    movapd  16(%r13,%r9,8), %xmm1 // [vy0, vz0]
    movsd   32(%r13,%r9,8), %xmm2 // q0

    // Load s
    movapd  (%r14,%r10,8), %xmm3 // [rho_s, vx_s]
    movapd  16(%r14,%r10,8), %xmm4 // [vy_s, vz_s]
    movsd   32(%r14,%r10,8), %xmm5 // q_s

    // Load flux left
    movapd  (%r15,%r11,8), %xmm6 // [F-_mass, F-_mx]
    movapd  16(%r15,%r11,8), %xmm7// [F-_my, F-_mz]
    movsd   32(%r15,%r11,8), %xmm8 // F-_E

    // Load flux right
    leaq    5(%r11), %r12        // i*5+5
    movapd  (%r15,%r12,8), %xmm9 // [F+_mass, F+_mx]
    movapd  16(%r15,%r12,8), %xmm10// [F+_my, F+_mz]
    movsd   32(%r15,%r12,8), %xmm11// F+_E

    // Compute differences and scale
    subpd   %xmm6, %xmm9
    subpd   %xmm7, %xmm10
    subsd   %xmm8, %xmm11
    // multiply by 1/dx (xmm13)
    mulsd   %xmm13, %xmm9
    mulsd   %xmm13, %xmm10
    mulsd   %xmm13, %xmm11

    // Now xmm9 = [DF_mass, DF_mx], xmm10 = [DF_my, DF_mz], xmm11 = DF_E

    // Compute rho~ = c1*rho0 + c2*rho_s - theta*DF_mass
    movsd   %xmm8, %xmm14       // c1 (but xmm8 is clobbered! we used it for F-_E)
    // So we must use other registers for constants.

    // We'll store constants in callee-saved integer regs? But need FP.
    // Let's push xmm registers? That's not allowed easily.
    // Better: use memory for constants.

    // We'll reserve stack for doubles: 
    // -8(%rsp) = c1, -16(%rsp)=c2, -24(%rsp)=theta, -32(%rsp)=smalldens, -40(%rsp)=smalle
    // -48(%rsp)=1/dx
    // But we only pushed 8 bytes. We'll sub more.

    // Let's restructure the prologue.

    .Lend_loop_label:
    // We'll rewrite the whole function cleanly.

    // Actually, let's just start over with a clean implementation.

    // Clean version:

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    // Store constants and loop counter
    movq   %rdi, %r12          // n
    movq   %rsi, %r13          // s0
    movq   %rdx, %r14          // s
    movq   %rcx, %r15          // flux

    // Compute 1/dx
    movsd  .Lone(%rip), %xmm14
    divsd  %xmm1, %xmm14      // xmm14 = 1/dx

    // theta = dt*c3
    movsd  %xmm4, %xmm15
    mulsd  %xmm0, %xmm15      // theta

    // Store constants
    movsd  %xmm2, -8(%rsp)    // c1
    movsd  %xmm3, -16(%rsp)   // c2
    movsd  %xmm15, -24(%rsp)  // theta
    movsd  %xmm5, -32(%rsp)   // smalldens
    movsd  %xmm6, -40(%rsp)   // smalle
    movsd  %xmm14, -48(%rsp)  // invdx

    xorl   %ebx, %ebx         // i = 0

.Lloop:
    // Check n
    cmpq   %rbx, %r12
    jle    .Lend

    // Compute indices: 6*i for s0/s, 5*i for flux
    leaq   (%rbx,%rbx,2), %rax  // 3*i
    leaq   (%rax,%rax,2), %rax  // 6*i
    leaq   (%rbx,%rbx,4), %rcx  // 5*i

    // Load s0
    movsd  (%r13,%rax,8), %xmm0   // rho0
    movsd  8(%r13,%rax,8), %xmm1  // vx0
    movsd  16(%r13,%rax,8), %xmm2 // vy0
    movsd  24(%r13,%rax,8), %xmm3 // vz0
    movsd  32(%r13,%rax,8), %xmm4 // q0

    // Load s
    movsd  (%r14,%rax,8), %xmm5   // rho_s
    movsd  8(%r14,%rax,8), %xmm6  // vx_s
    movsd  16(%r14,%rax,8), %xmm7 // vy_s
    movsd  24(%r14,%rax,8), %xmm8 // vz_s
    movsd  32(%r14,%rax,8), %xmm9 // q_s

    // Load flux left (i)
    movsd  (%r15,%rcx,8), %xmm10  // F-_mass
    movsd  8(%r15,%rcx,8), %xmm11 // F-_mx
    movsd  16(%r15,%rcx,8), %xmm12// F-_my
    movsd  24(%r15,%rcx,8), %xmm13// F-_mz
    movsd  32(%r15,%rcx,8), %xmm14// F-_E

    // Load flux right (i+1)
    leaq   5(%rcx), %rdx
    movsd  (%r15,%rdx,8), %xmm15 // F+_mass
    movsd  8(%r15,%rdx,8), %xmm2 // F+_mx (reuse)
    movsd  16(%r15,%rdx,8), %xmm3// F+_my
    movsd  24(%r15,%rdx,8), %xmm4// F+_mz
    movsd  32(%r15,%rdx,8), %xmm5// F+_E

    // Compute DF
    subsd  %xmm10, %xmm15   // DF_mass
    subsd  %xmm11, %xmm2    // DF_mx
    subsd  %xmm12, %xmm3    // DF_my
    subsd  %xmm13, %xmm4    // DF_mz
    subsd  %xmm14, %xmm5    // DF_E
    mulsd  -48(%rsp), %xmm15 // scale by 1/dx
    mulsd  -48(%rsp), %xmm2
    mulsd  -48(%rsp), %xmm3
    mulsd  -48(%rsp), %xmm4
    mulsd  -48(%rsp), %xmm5

    // Compute rho~
    movsd  -8(%rsp), %xmm14  // c1
    mulsd  %xmm0, %xmm14     // c1*rho0
    movsd  -16(%rsp), %xmm13 // c2
    mulsd  %xmm5, %xmm13     // c2*rho_s
    addsd  %xmm13, %xmm14
    movsd  -24(%rsp), %xmm13 // theta
    mulsd  %xmm15, %xmm13    // theta*DF_mass
    subsd  %xmm13, %xmm14    // rho~
    maxsd  -32(%rsp), %xmm14 // rho+ 

    // Compute mx~
    // mvx~ = c1*rho0*vx0 + c2*rho_s*vx_s - theta*DF_mx
    movsd  %xmm8, %xmm13     // c1
    mulsd  %xmm0, %xmm13
    mulsd  %xmm1, %xmm13     // c1*rho0*vx0
    movsd  -16(%rsp), %xmm15 // c2
    mulsd  %xmm5, %xmm15     // c2*rho_s
    mulsd  %xmm6, %xmm15     // c2*rho_s*vx_s
    addsd  %xmm13, %xmm15
    movsd  -24(%rsp), %xmm13 // theta
    mulsd  %xmm2, %xmm13     // theta*DF_mx
    subsd  %xmm13, %xmm15    // mvx~

    // Compute my~
    movsd  %xmm8, %xmm13     // c1
    mulsd  %xmm0, %xmm13
    mulsd  %xmm2, %xmm13     // c1*rho0*vy0
    movsd  -16(%rsp), %xmm1  // c2
    mulsd  %xmm5, %xmm1
    mulsd  %xmm7, %xmm1      // c2*rho_s*vy_s
    addsd  %xmm13, %xmm1
    movsd  -24(%rsp), %xmm13
    mulsd  %xmm3, %xmm13
    subsd  %xmm13, %xmm1     // mvy~

    // Compute mz~
    movsd  %xmm8, %xmm13     // c1
    mulsd  %xmm0, %xmm13
    mulsd  %xmm3, %xmm13     // c1*rho0*vz0
    movsd  -16(%rsp), %xmm0  // c2
    mulsd  %xmm5, %xmm0
    mulsd  %xmm8, %xmm0      // c2*rho_s*vz_s
    addsd  %xmm13, %xmm0
    movsd  -24(%rsp), %xmm13
    mulsd  %xmm4, %xmm13
    subsd  %xmm13, %xmm0     // mvz~

    // Compute q~
    movsd  %xmm8, %xmm13     // c1
    mulsd  %xmm4, %xmm13     // c1*q0
    movsd  -16(%rsp), %xmm3  // c2
    mulsd  %xmm9, %xmm3      // c2*q_s
    addsd  %xmm13, %xmm3
    movsd  -24(%rsp), %xmm13
    mulsd  %xmm5, %xmm13     // theta*DF_E
    subsd  %xmm13, %xmm3     // q~

    // Now compute u+
    // ux+ = mx~/rho+
    movsd  %xmm15, %xmm13
    divsd  %xmm14, %xmm13    // ux+
    // uy+
    movsd  %xmm1, %xmm10
    divsd  %xmm14, %xmm10    // uy+
    // uz+
    movsd  %xmm0, %xmm11
    divsd  %xmm14, %xmm11    // uz+

    // q+ = max(e_min, q~/rho+)
    movsd  %xmm3, %xmm12
    divsd  %xmm14, %xmm12
    maxsd  -40(%rsp), %xmm12 // q+

    // k+ = 0.5*(ux^2+uy^2+uz^2)
    movsd  %xmm13, %xmm3
    mulsd  %xmm13, %xmm3     // ux^2
    movsd  %xmm10, %xmm4
    mulsd  %xmm10, %xmm4
    addsd  %xmm4, %xmm3
    movsd  %xmm11, %xmm4
    mulsd  %xmm11, %xmm4
    addsd  %xmm4, %xmm3
    mulsd  .Lhalf(%rip), %xmm3 // k+

    // e+ = max(e_min, q+ - k+)
    movsd  %xmm12, %xmm4
    subsd  %xmm3, %xmm4
    maxsd  -40(%rsp), %xmm4 // e+

    // Store to s[i]
    movsd  %xmm14, (%r14,%rax,8)   // rho+
    movsd  %xmm13, 8(%r14,%rax,8)  // ux+
    movsd  %xmm10, 16(%r14,%rax,8) // uy+
    movsd  %xmm11, 24(%r14,%rax,8) // uz+
    movsd  %xmm12, 32(%r14,%rax,8) // q+
    movsd  %xmm4, 40(%r14,%rax,8)  // e+

    incq   %rbx
    jmp    .Lloop

.Lend:
    addq   $32, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    ret

    .section .rodata
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5

    .size spark_rkupdate, .-spark_rkupdate
