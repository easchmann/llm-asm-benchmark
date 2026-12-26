    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

// double spark_cfldt(long n, const double *q, double dx, double cfl)
//   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
//
// Returns max over cells of (|vx| + sqrt(gamc*pres/dens)) / dx, inverted:
//   maxrate != 0 ? cfl/maxrate : DBL_MAX
//
// Since cfl > 0, the comparison rate*cfl > maxrate*cfl is equivalent to
// rate > maxrate, so the loop is a plain maximum reduction.

spark_cfldt:
    .cfi_startproc

    vmovsd      %xmm1, %xmm1, %xmm9         # xmm9 = cfl
    vmovsd      .LC_one(%rip), %xmm2
    vdivsd      %xmm0, %xmm2, %xmm8         # xmm8 = inv = 1.0/dx

    vxorpd      %xmm7, %xmm7, %xmm7         # scalar max = 0.0
    vxorpd      %ymm3, %ymm3, %ymm3         # vector max = 0.0

    vbroadcastsd .LC_absmask(%rip), %ymm10  # |x| mask
    vbroadcastsd %xmm8, %ymm11              # inv broadcast

    movq        %rdi, %rcx                  # remaining cells
    movq        %rsi, %rdx                  # cursor

    cmpq        $4, %rcx
    jl          .Ltail

    vmovdqa     .LC_idx32(%rip), %xmm12     # {0,7,14,21} 32-bit dword indices

.Lvec_loop:
    // Gather dens (offset 0), velx (1), pres (4), gamc (5) for 4 cells.
    vpcmpeqd    %xmm13, %xmm13, %xmm13
    vcvtdq2pd   %xmm13, %ymm0               # dummy to keep ymm0 defined
    vpcmpeqd    %xmm13, %xmm13, %xmm13
    vxorpd      %ymm4, %ymm4, %ymm4
    vgatherdpd  %ymm13, (%rdx,%xmm12,8), %ymm4   # ymm4 = dens

    vpcmpeqd    %xmm13, %xmm13, %xmm13
    vxorpd      %ymm5, %ymm5, %ymm5
    vgatherdpd  %ymm13, 8(%rdx,%xmm12,8), %ymm5  # ymm5 = velx

    vpcmpeqd    %xmm13, %xmm13, %xmm13
    vxorpd      %ymm6, %ymm6, %ymm6
    vgatherdpd  %ymm13, 32(%rdx,%xmm12,8), %ymm6 # ymm6 = pres

    vpcmpeqd    %xmm13, %xmm13, %xmm13
    vxorpd      %ymm2, %ymm2, %ymm2
    vgatherdpd  %ymm13, 40(%rdx,%xmm12,8), %ymm2 # ymm2 = gamc

    vmulpd      %ymm6, %ymm2, %ymm2         # gamc*pres
    vdivpd      %ymm4, %ymm2, %ymm2         # /dens
    vsqrtpd     %ymm2, %ymm2                # sound speed
    vandpd      %ymm10, %ymm5, %ymm5        # |velx|
    vaddpd      %ymm2, %ymm5, %ymm5
    vmulpd      %ymm11, %ymm5, %ymm5        # * inv
    vmaxpd      %ymm5, %ymm3, %ymm3         # running max

    addq        $224, %rdx                  # 4 cells * 7 doubles * 8 bytes
    subq        $4, %rcx
    cmpq        $4, %rcx
    jge         .Lvec_loop

    // horizontal max of ymm3 into xmm7
    vextractf128 $1, %ymm3, %xmm0
    vmaxpd      %xmm0, %xmm3, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vmaxsd      %xmm1, %xmm0, %xmm7

.Ltail:
    testq       %rcx, %rcx
    jle         .Ldone_loop

.Ltail_loop:
    vmovsd      (%rdx), %xmm0               # dens
    vmovsd      8(%rdx), %xmm1              # velx
    vmovsd      32(%rdx), %xmm2             # pres
    vmovsd      40(%rdx), %xmm4             # gamc
    vmulsd      %xmm2, %xmm4, %xmm4
    vdivsd      %xmm0, %xmm4, %xmm4
    vsqrtsd     %xmm4, %xmm4, %xmm4
    vandpd      %xmm10, %xmm1, %xmm1        # |velx| (low lane of mask)
    vaddsd      %xmm4, %xmm1, %xmm1
    vmulsd      %xmm8, %xmm1, %xmm1
    vmaxsd      %xmm1, %xmm7, %xmm7

    addq        $56, %rdx
    decq        %rcx
    jnz         .Ltail_loop

.Ldone_loop:
    // maxrate in xmm7; NaN-safe behaviour not required (inputs are finite).
    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm7
    jp          .Lnonzero                   # NaN -> treat as != 0
    jne         .Lnonzero
    vmovsd      .LC_dblmax(%rip), %xmm0
    vzeroupper
    ret

.Lnonzero:
    vdivsd      %xmm7, %xmm9, %xmm0         # cfl / maxrate
    vzeroupper
    ret
    .cfi_endproc
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 32
.LC_absmask:
    .quad 0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_dblmax:
    .quad 0x7fefffffffffffff
    .align 16
.LC_idx32:
    .long 0
    .long 7
    .long 14
    .long 21
