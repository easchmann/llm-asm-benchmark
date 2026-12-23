    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

// double spark_cfldt(long n, const double *q, double dx, double cfl)
//   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
//
// layout per cell (7 doubles):
//   +0  DENS
//   +8  VELX
//   +16 VELY
//   +24 VELZ
//   +32 PRES
//   +40 GAMC
//   +48 RHOE
//
// Since cfl > 0, (rate*cfl > maxrate*cfl) <=> (rate > maxrate).
spark_cfldt:
    vmovsd      .Lone(%rip), %xmm2
    vdivsd      %xmm0, %xmm2, %xmm2         // inv = 1.0/dx
    vxorpd      %xmm3, %xmm3, %xmm3         // maxrate = 0.0

    testq       %rdi, %rdi
    jle         .Lfinish

    vmovsd      .Labsmask(%rip), %xmm5      // mask for fabs

.Lloop:
    vmovsd      40(%rsi), %xmm0             // gamc
    vmulsd      32(%rsi), %xmm0, %xmm0      // gamc * pres
    vdivsd      0(%rsi), %xmm0, %xmm0       // / dens
    vsqrtsd     %xmm0, %xmm0, %xmm0         // sound speed
    vmovsd      8(%rsi), %xmm4              // velx
    vandpd      %xmm5, %xmm4, %xmm4         // |velx|
    vaddsd      %xmm0, %xmm4, %xmm0         // u + c
    vmulsd      %xmm2, %xmm0, %xmm0         // rate = (u+c)*inv

    // if (rate > maxrate) maxrate = rate;  (false if rate is NaN)
    vcmpsd      $0x1e, %xmm3, %xmm0, %xmm6  // gt_oq: rate > maxrate
    vblendvpd   %xmm6, %xmm0, %xmm3, %xmm3

    addq        $56, %rsi                   // 7 doubles
    decq        %rdi
    jnz         .Lloop

.Lfinish:
    // return maxrate != 0.0 ? cfl / maxrate : DBL_MAX;
    vxorpd      %xmm7, %xmm7, %xmm7
    vucomisd    %xmm7, %xmm3
    jp          .Ldivide                    // NaN != 0.0 -> divide
    jne         .Ldivide
    vmovsd      .Ldblmax(%rip), %xmm0
    ret

.Ldivide:
    vmovapd     %xmm1, %xmm0
    vdivsd      %xmm3, %xmm0, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.Lone:
    .quad 0x3ff0000000000000        /* 1.0 */
.Labsmask:
    .quad 0x7fffffffffffffff
.Ldblmax:
    .quad 0x7fefffffffffffff        /* DBL_MAX */

    .section .note.GNU-stack,"",@progbits
