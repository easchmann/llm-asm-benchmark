/* spark_rkupdate: 
   void spark_rkupdate(long n, const double *s0, double *s, const double *flux, 
                       double dt, double dx, double c1, double c2, double c3, 
                       double smalldens, double smalle) */

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    // Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           // align stack to 16 bytes

    // Move arguments to callee-saved regs
    movq    %rdi, %r15         // n
    movq    %rsi, %r12         // s0
    movq    %rdx, %r13         // s
    movq    %rcx, %r14         // flux

    // Move scalar args to XMM registers (already in xmm0..xmm5)
    // xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
    // We'll keep them in fixed YMM (or XMM) registers that we won't overwrite.

    // Broadcast scalars into YMM registers for vector ops
    vbroadcastsd %xmm0, %ymm8      // dt
    vbroadcastsd %xmm1, %ymm9      // dx
    vbroadcastsd %xmm2, %ymm10     // c1
    vbroadcastsd %xmm3, %ymm11     // c2
    vbroadcastsd %xmm4, %ymm12     // c3
    vbroadcastsd %xmm5, %ymm13     // smalldens
    vbroadcastsd %xmm6, %ymm14     // smalle

    // We'll also need constant -1.0 for sign flips
    movq    $0xBFF0000000000000, %rax
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15   // -1.0

    // Loop over cells
    xorl    %ebx, %ebx            // i = 0

.Lloop:
    cmpq    %r15, %rbx
    jae     .Lend

    // Load s0 cell
    imulq   $48, %rbx, %rax       // 6 doubles * 8 bytes = 48
    movq    %r12, %rcx
    addq    %rax, %rcx            // &s0[i]
    
    // Load s cell
    movq    %r13, %rdx
    addq    %rax, %rdx            // &s[i]

    // Load U0 = (rho0, rho0*vx0, ...)
    vmovupd (%rcx), %ymm0         // rho0, vx0, vy0, vz0
    vmovupd 32(%rcx), %ymm1       // E0, junk, junk, junk (but only first is used)

    // Extract components individually or use shuffles
    vpermq $0x00, %ymm0, %ymm2    // ymm2 = rho0 repeated
    vpermq $0x55, %ymm0, %ymm3    // ymm3 = vx0 repeated
    vpermq $0xAA, %ymm0, %ymm4    // ymm4 = vy0 repeated
    vpermq $0xFF, %ymm0, %ymm5    // ymm5 = vz0 repeated

    // Build U0[0..4] = rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0
    // Put into ymm6 (5 values, we'll use lanes 0-4)
    vmulpd  %ymm2, %ymm3, %ymm3   // rho0*vx0
    vmulpd  %ymm2, %ymm4, %ymm4   // rho0*vy0
    vmulpd  %ymm2, %ymm5, %ymm5   // rho0*vz0
    vmovddup %xmm1, %xmm0         // only first double in ymm1 is E0; duplicate it
    vinsertf128 $1, %xmm0, %ymm0, %ymm0 // maybe simpler: vbroadcastsd from memory? 
    // Better: just broadcast E0 from memory
    vbroadcastsd 32(%rcx), %ymm0  // E0
    vmulpd  %ymm2, %ymm0, %ymm0   // rho0*E0

    // Now build U0 vector in ymm6 = [rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0, 0,0,0]
    // Use vinsertf128 etc — but we'll do simpler: store manually to stack
    subq    $64, %rsp
    vmovsd  %xmm2, (%rsp)         // rho0
    vmovsd  %xmm3, 8(%rsp)        // rho0*vx0
    vmovsd  %xmm4, 16(%rsp)       // rho0*vy0
    vmovsd  %xmm5, 24(%rsp)       // rho0*vz0
    vmovsd  %xmm0, 32(%rsp)       // rho0*E0
    // load as ymm6
    vmovupd (%rsp), %ymm6
    addq    $64, %rsp

    // Load Us from s[i]
    // same pattern
    vmovupd (%rdx), %ymm0         // rho, vx, vy, vz
    vbroadcastsd 32(%rdx), %ymm1  // E

    vpermq $0x00, %ymm0, %ymm2    // rho
    vpermq $0x55, %ymm0, %ymm3    // vx
    vpermq $0xAA, %ymm0, %ymm4    // vy
    vpermq $0xFF, %ymm0, %ymm5    // vz

    vmulpd  %ymm2, %ymm3, %ymm3   // rho*vx
    vmulpd  %ymm2, %ymm4, %ymm4   // rho*vy
    vmulpd  %ymm2, %ymm5, %ymm5   // rho*vz
    vmulpd  %ymm2, %ymm1, %ymm1   // rho*E

    subq    $64, %rsp
    vmovsd  %xmm2, (%rsp)
    vmovsd  %xmm3, 8(%rsp)
    vmovsd  %xmm4, 16(%rsp)
    vmovsd  %xmm5, 24(%rsp)
    vmovsd  %xmm1, 32(%rsp)
    vmovupd (%rsp), %ymm7         // Us in ymm7
    addq    $64, %rsp

    // Now compute flux difference: flux[i+1] - flux[i]
    // face i is left, i+1 is right
    imulq   $40, %rbx, %rax       // 5 doubles * 8 = 40 per face
    movq    %r14, %rcx
    addq    %rax, %rcx            // &flux[i]
    addq    $40, %rcx             // &flux[i+1]

    // Load flux[i+1] into ymm0, flux[i] into ymm1
    vmovupd (%rcx), %ymm0
    vmovupd -40(%rcx), %ymm1

    vsubpd  %ymm1, %ymm0, %ymm0   // diff in ymm0

    // multiply by -(dt/dx)
    vdivpd  %ymm9, %ymm8, %ymm1   // dt/dx
    vmulpd  %ymm15, %ymm1, %ymm1  // -(dt/dx)
    vmulpd  %ymm1, %ymm0, %ymm0   // scale diff

    // Now compute W[k] = c1*U0[k] + c2*Us[k] + c3 * flux_diff
    vmulpd  %ymm10, %ymm6, %ymm2   // c1*U0
    vmulpd  %ymm11, %ymm7, %ymm3   // c2*Us
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm12, %ymm0, %ymm0   // c3 * diff
    vaddpd  %ymm0, %ymm2, %ymm2    // W vector

    // Now extract rho' = max(W[0], smalldens)
    vpermq $0x00, %ymm2, %ymm3     // broadcast W[0]
    vmaxpd  %ymm13, %ymm3, %ymm3   // rho' = max(W[0], smalldens)
    // store rho'
    vmovsd  %xmm3, (%rdx)          // s[0]

    // vz' = W[3]/rho', etc
    vpermq $0x55, %ymm2, %ymm4     // W[1]
    vpermq $0xAA, %ymm2, %ymm5     // W[2]
    vpermq $0xFF, %ymm2, %ymm6     // W[3]

    vdivpd  %ymm3, %ymm4, %ymm4   // vx'
    vdivpd  %ymm3, %ymm5, %ymm5   // vy'
    vdivpd  %ymm3, %ymm6, %ymm6   // vz'

    // store velocities
    vmovsd  %xmm4, 8(%rdx)
    vmovsd  %xmm5, 16(%rdx)
    vmovsd  %xmm6, 24(%rdx)

    // E' = max(W[4]/rho', smalle)
    vpermq $0x00, %ymm2, %ymm0     // W[0] (actually rho' before division) -- need W[4]
    // extract W[4] from ymm2: lane 4 (index 4)
    vextractf128 $1, %ymm2, %xmm7  // lanes 4-7 into xmm7
    vmovddup %xmm7, %xmm0          // W[4] (first double)
    vdivpd  %xmm3, %xmm0, %xmm0    // W[4]/rho'
    vmaxsd  %xmm14, %xmm0, %xmm0   // E'
    vmovsd  %xmm0, 32(%rdx)        // s[5]

    // compute e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    vmulpd  %ymm4, %ymm4, %ymm1    // vx'^2
    vfmadd231pd %ymm5, %ymm5, %ymm1 // + vy'^2
    vfmadd231pd %ymm6, %ymm6, %ymm1 // + vz'^2
    vmulpd  %ymm0, %ymm0, %ymm2   // temp to scale by 0.5
    // Actually 0.5 constant
    movq    $0x3FE0000000000000, %rax
    vmovq   %rax, %xmm7
    vbroadcastsd %xmm7, %ymm7
    vmulpd  %ymm7, %ymm1, %ymm1    // 0.5 * sum_sq
    vsubpd  %ymm1, %ymm0, %ymm0    // E' - 0.5*sum
    vmaxpd  %ymm14, %ymm0, %ymm0   // max(..., smalle)
    vmovsd  %xmm0, 40(%rdx)        // s[5]

    // advance loop
    incq    %rbx
    jmp     .Lloop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spark_rkupdate, .-spark_rkupdate
