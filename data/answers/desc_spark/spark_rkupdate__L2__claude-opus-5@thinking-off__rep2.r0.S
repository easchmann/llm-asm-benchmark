    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

// void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
//                     double dt, double dx, double c1, double c2, double c3,
//                     double smalldens, double smalle)
//
// rdi = n, rsi = s0, rdx = s, rcx = flux
// xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
// xmm5 = smalldens, xmm6 = smalle
//
// Per cell i:
//   U  = c1*U0 + c2*Us - (c3*dt/dx)*(F[i+1] - F[i])
//   rho+ = max(rho~, smalldens)
//   u+   = m~ / rho+
//   q+   = max(smalle, E~ / rho+)
//   k+   = 0.5*|u+|^2
//   e+   = max(smalle, q+ - k+)

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    // xmm7 = -(c3*dt)/dx
    vmulsd  %xmm0, %xmm4, %xmm7          // c3*dt
    vdivsd  %xmm1, %xmm7, %xmm7          // (c3*dt)/dx
    vxorpd  %xmm8, %xmm8, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm7          // negate

    vbroadcastsd %xmm2, %ymm12           // a = c1
    vbroadcastsd %xmm3, %ymm13           // b = c2
    vbroadcastsd %xmm7, %ymm14           // -theta/dx

    vmovapd %xmm5, %xmm9                 // rho_min = smalldens
    vmovapd %xmm6, %xmm10                // e_min   = smalle
    vmovsd  .Lhalf(%rip), %xmm11         // 0.5

    xorq    %r8, %r8                     // i = 0

.Lloop:
    // ---------- U0 conservative ----------
    vmovsd  0(%rsi), %xmm0               // rho0
    vmovupd 8(%rsi), %ymm1               // vx0, vy0, vz0, q0
    vbroadcastsd 0(%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1          // rho0*(u0, q0)

    // ---------- Us conservative ----------
    vmovsd  0(%rdx), %xmm3               // rhos
    vmovupd 8(%rdx), %ymm4               // vxs, vys, vzs, qs
    vbroadcastsd 0(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4          // rhos*(us, qs)

    // ---------- a*U0 + b*Us ----------
    vmulsd  %xmm12, %xmm0, %xmm6         // a*rho0
    vmulsd  %xmm13, %xmm3, %xmm7         // b*rhos
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulpd  %ymm12, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    // ---------- flux difference (mass) ----------
    vmovsd  40(%rcx), %xmm7              // F+ mass
    vsubsd  0(%rcx), %xmm7, %xmm7        // F+ - F-
    vmulsd  %xmm14, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6          // rho~

    // ---------- flux difference (momentum + energy) ----------
    vmovupd 48(%rcx), %ymm4              // F+ comps 1..4
    vmovupd 8(%rcx), %ymm5               // F- comps 1..4
    vsubpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1          // (mx~, my~, mz~, E~)

    // ---------- rho+ ----------
    vmaxsd  %xmm9, %xmm6, %xmm6

    // ---------- divide by rho+ ----------
    vbroadcastsd %xmm6, %ymm7
    vdivpd  %ymm7, %ymm1, %ymm1          // (ux, uy, uz, E~/rho+)

    // ---------- q+ ----------
    vextractf128 $1, %ymm1, %xmm4        // [uz, E~/rho+]
    vunpckhpd %xmm4, %xmm4, %xmm5        // E~/rho+
    vmaxsd  %xmm5, %xmm10, %xmm5         // q+ = max(e_min, .)

    // ---------- k+ = 0.5*|u+|^2 ----------
    vmulpd  %ymm1, %ymm1, %ymm8          // (ux^2, uy^2, uz^2, *)
    vextractf128 $1, %ymm8, %xmm2        // (uz^2, *)
    vaddsd  %xmm2, %xmm8, %xmm2          // ux^2 + uz^2
    vunpckhpd %xmm8, %xmm8, %xmm3        // uy^2
    vaddsd  %xmm3, %xmm2, %xmm2          // |u|^2
    vmulsd  %xmm11, %xmm2, %xmm2         // k+

    // ---------- e+ ----------
    vsubsd  %xmm2, %xmm5, %xmm2          // q+ - k+
    vmaxsd  %xmm2, %xmm10, %xmm2         // e+

    // ---------- store ----------
    vmovsd  %xmm6, 0(%rdx)               // rho+
    vmovupd %xmm1, 8(%rdx)               // ux, uy
    vmovsd  %xmm4, 24(%rdx)              // uz
    vmovsd  %xmm5, 32(%rdx)              // q+
    vmovsd  %xmm2, 40(%rdx)              // e+

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    addq    $1, %r8
    cmpq    %rdi, %r8
    jl      .Lloop

    vzeroupper
.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .quad 0x3fe0000000000000             // 0.5

    .section .note.GNU-stack,"",@progbits
