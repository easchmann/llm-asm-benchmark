    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

// void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
//                     double dt, double dx, double c1, double c2, double c3,
//                     double smalldens, double smalle)
// Registers:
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
    subq    $16, %rsp

    // Store n and pointers
    movq    %rdi, %r12          // n
    movq    %rsi, %r13          // s0
    movq    %rdx, %r14          // s
    movq    %rcx, %r15          // flux

    // Compute 1/dx
    movsd   .Lone(%rip), %xmm14
    divsd   %xmm1, %xmm14       // xmm14 = 1/dx

    // theta = dt * c3
    movsd   %xmm4, %xmm15
    mulsd   %xmm0, %xmm15       // theta

    // Save constants to stack
    movsd   %xmm2, (%rsp)       // c1
    movsd   %xmm3, 8(%rsp)      // c2
    movsd   %xmm15, 16(%rsp)    // theta
    movsd   %xmm5, 24(%rsp)     // smalldens
    movsd   %xmm6, 32(%rsp)     // smalle
    movsd   %xmm14, 40(%rsp)    // invdx

    xorl    %ebx, %ebx          // i = 0

.Lloop:
    cmpq    %r12, %rbx
    jge     .Lend

    // Compute indices
    leaq    (%rbx,%rbx,2), %rax // 3*i
    leaq    (%rax,%rax,2), %rax // 6*i  (for s0 and s)
    leaq    (%rbx,%rbx,4), %rcx // 5*i  (for flux)

    // Load s0 values
    movsd   (%r13,%rax,8), %xmm0   // rho0
    movsd   8(%r13,%rax,8), %xmm1  // vx0
    movsd   16(%r13,%rax,8), %xmm2 // vy0
    movsd   24(%r13,%rax,8), %xmm3 // vz0
    movsd   32(%r13,%rax,8), %xmm4 // q0

    // Load s values
    movsd   (%r14,%rax,8), %xmm5   // rho_s
    movsd   8(%r14,%rax,8), %xmm6  // vx_s
    movsd   16(%r14,%rax,8), %xmm7 // vy_s
    movsd   24(%r14,%rax,8), %xmm8 // vz_s
    movsd   32(%r14,%rax,8), %xmm9 // q_s

    // Load flux left (face i)
    movsd   (%r15,%rcx,8), %xmm10  // F-_mass
    movsd   8(%r15,%rcx,8), %xmm11 // F-_mx
    movsd   16(%r15,%rcx,8), %xmm12// F-_my
    movsd   24(%r15,%rcx,8), %xmm13// F-_mz
    movsd   32(%r15,%rcx,8), %xmm14// F-_E

    // Load flux right (face i+1)
    leaq    5(%rcx), %rdx
    movsd   (%r15,%rdx,8), %xmm15 // F+_mass
    movsd   8(%r15,%rdx,8), %xmm2 // F+_mx
    movsd   16(%r15,%rdx,8), %xmm3// F+_my
    movsd   24(%r15,%rdx,8), %xmm4// F+_mz
    movsd   32(%r15,%rdx,8), %xmm5// F+_E

    // Compute differences DF = (F+ - F-)/dx
    subsd   %xmm10, %xmm15   // DF_mass
    subsd   %xmm11, %xmm2    // DF_mx
    subsd   %xmm12, %xmm3    // DF_my
    subsd   %xmm13, %xmm4    // DF_mz
    subsd   %xmm14, %xmm5    // DF_E

    // Multiply by 1/dx
    mulsd   40(%rsp), %xmm15
    mulsd   40(%rsp), %xmm2
    mulsd   40(%rsp), %xmm3
    mulsd   40(%rsp), %xmm4
    mulsd   40(%rsp), %xmm5

    // Compute rho~ = c1*rho0 + c2*rho_s - theta*DF_mass
    movsd   (%rsp), %xmm14   // c1
    mulsd   %xmm0, %xmm14    // c1*rho0
    movsd   8(%rsp), %xmm13  // c2
    mulsd   %xmm5, %xmm13    // c2*rho_s  (note: rho_s is in xmm5)
    addsd   %xmm13, %xmm14
    movsd   16(%rsp), %xmm13 // theta
    mulsd   %xmm15, %xmm13   // theta*DF_mass
    subsd   %xmm13, %xmm14   // rho~
    maxsd   24(%rsp), %xmm14 // rho+ = max(rho~, smalldens)

    // Compute mx~ = c1*rho0*vx0 + c2*rho_s*vx_s - theta*DF_mx
    movsd   (%rsp), %xmm13   // c1
    mulsd   %xmm0, %xmm13
    mulsd   %xmm1, %xmm13    // c1*rho0*vx0
    movsd   8(%rsp), %xmm1   // c2
    mulsd   %xmm5, %xmm1     // c2*rho_s
    mulsd   %xmm6, %xmm1     // c2*rho_s*vx_s
    addsd   %xmm13, %xmm1
    movsd   16(%rsp), %xmm13 // theta
    mulsd   %xmm2, %xmm13    // theta*DF_mx
    subsd   %xmm13, %xmm1    // mx~

    // Compute my~ = c1*rho0*vy0 + c2*rho_s*vy_s - theta*DF_my
    movsd   (%rsp), %xmm13   // c1
    mulsd   %xmm0, %xmm13
    mulsd   %xmm2, %xmm13    // c1*rho0*vy0
    movsd   8(%rsp), %xmm2   // c2
    mulsd   %xmm5, %xmm2     // c2*rho_s
    mulsd   %xmm7, %xmm2     // c2*rho_s*vy_s
    addsd   %xmm13, %xmm2
    movsd   16(%rsp), %xmm13
    mulsd   %xmm3, %xmm13    // theta*DF_my
    subsd   %xmm13, %xmm2    // my~

    // Compute mz~ = c1*rho0*vz0 + c2*rho_s*vz_s - theta*DF_mz
    movsd   (%rsp), %xmm13   // c1
    mulsd   %xmm0, %xmm13
    mulsd   %xmm3, %xmm13    // c1*rho0*vz0
    movsd   8(%rsp), %xmm3   // c2
    mulsd   %xmm5, %xmm3     // c2*rho_s
    mulsd   %xmm8, %xmm3     // c2*rho_s*vz_s
    addsd   %xmm13, %xmm3
    movsd   16(%rsp), %xmm13
    mulsd   %xmm4, %xmm13    // theta*DF_mz
    subsd   %xmm13, %xmm3    // mz~

    // Compute q~ = c1*q0 + c2*q_s - theta*DF_E
    movsd   (%rsp), %xmm13   // c1
    mulsd   %xmm4, %xmm13    // c1*q0
    movsd   8(%rsp), %xmm4   // c2
    mulsd   %xmm9, %xmm4     // c2*q_s
    addsd   %xmm13, %xmm4
    movsd   16(%rsp), %xmm13 // theta
    mulsd   %xmm5, %xmm13    // theta*DF_E
    subsd   %xmm13, %xmm4    // q~

    // Compute ux+ = mx~/rho+
    movsd   %xmm1, %xmm10
    divsd   %xmm14, %xmm10   // ux+

    // Compute uy+ = my~/rho+
    movsd   %xmm2, %xmm11
    divsd   %xmm14, %xmm11   // uy+

    // Compute uz+ = mz~/rho+
    movsd   %xmm3, %xmm12
    divsd   %xmm14, %xmm12   // uz+

    // q+ = max(e_min, q~/rho+)
    movsd   %xmm4, %xmm13
    divsd   %xmm14, %xmm13
    maxsd   32(%rsp), %xmm13 // q+

    // k+ = 0.5*(ux^2+uy^2+uz^2)
    movsd   %xmm10, %xmm4
    mulsd   %xmm10, %xmm4    // ux^2
    movsd   %xmm11, %xmm5
    mulsd   %xmm11, %xmm5    // uy^2
    addsd   %xmm5, %xmm4
    movsd   %xmm12, %xmm5
    mulsd   %xmm12, %xmm5    // uz^2
    addsd   %xmm5, %xmm4
    mulsd   .Lhalf(%rip), %xmm4 // k+

    // e+ = max(e_min, q+ - k+)
    movsd   %xmm13, %xmm5
    subsd   %xmm4, %xmm5
    maxsd   32(%rsp), %xmm5  // e+

    // Store to s[i]
    movsd   %xmm14, (%r14,%rax,8)   // rho+
    movsd   %xmm10, 8(%r14,%rax,8)  // ux+
    movsd   %xmm11, 16(%r14,%rax,8) // uy+
    movsd   %xmm12, 24(%r14,%rax,8) // uz+
    movsd   %xmm13, 32(%r14,%rax,8) // q+
    movsd   %xmm5, 40(%r14,%rax,8)  // e+

    incq    %rbx
    jmp     .Lloop

.Lend:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5

    .size spark_rkupdate, .-spark_rkupdate
