    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

// double spark_cfldt(long n, const double *q, double dx, double cfl)
//   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
//
// rate_i = (|vx_i| + sqrt(gamc_i*pres_i/dens_i)) / dx
// maxrate = max_i rate_i (starting from 0.0)
// return maxrate != 0 ? cfl/maxrate : DBL_MAX
//
// Since cfl > 0, rate*cfl > maxrate*cfl  <=>  rate > maxrate, so the
// loop is a plain maximum reduction starting at 0.0.

spark_cfldt:
    .cfi_startproc

    vmovsd      %xmm1, %xmm1, %xmm9             # xmm9 = cfl
    vmovsd      .LC_one(%rip), %xmm2
    vdivsd      %xmm0, %xmm2, %xmm8             # xmm8 = inv = 1.0/dx

    vxorpd      %xmm7, %xmm7, %xmm7             # scalar running max = 0.0
    vxorpd      %ymm3, %ymm3, %ymm3             # vector running max = 0.0

    vbroadcastsd .LC_absmask(%rip), %ymm10      # abs mask
    vbroadcastsd %xmm8, %ymm11                  # inv broadcast

    movq        %rdi, %rcx                      # remaining cells
    movq        %rsi, %rdx                      # cursor

    cmpq        $4, %rcx
    jl          .Ltail

.Lvec_loop:
    // ---- build dens vector (offsets 0, 56, 112, 168) ----
    vmovsd      0(%rdx), %xmm4
    vmovhpd     56(%rdx), %xmm4, %xmm4          # {d0, d1}
    vmovsd      112(%rdx), %xmm0
    vmovhpd     168(%rdx), %xmm0, %xmm0         # {d2, d3}
    vinsertf128 $1, %xmm0, %ymm4, %ymm4         # ymm4 = dens

    // ---- build velx vector (offsets +8) ----
    vmovsd      8(%rdx), %xmm5
    vmovhpd     64(%rdx), %xmm5, %xmm5
    vmovsd      120(%rdx), %xmm0
    vmovhpd     176(%rdx), %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm5, %ymm5         # ymm5 = velx

    // ---- build pres vector (offsets +32) ----
    vmovsd      32(%rdx), %xmm6
    vmovhpd     88(%rdx), %xmm6, %xmm6
    vmovsd      144(%rdx), %xmm0
    vmovhpd     200(%rdx), %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm6, %ymm6         # ymm6 = pres

    // ---- build gamc vector (offsets +40) ----
    vmovsd      40(%rdx), %xmm2
    vmovhpd     96(%rdx), %xmm2, %xmm2
    vmovsd      152(%rdx), %xmm0
    vmovhpd     208(%rdx), %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm2, %ymm2         # ymm2 = gamc

    vmulpd      %ymm6, %ymm2, %ymm2             # gamc*pres
    vdivpd      %ymm4, %ymm2, %ymm2             # /dens
    vsqrtpd     %ymm2, %ymm2                    # sound speed
    vandpd      %ymm10, %ymm5, %ymm5            # |velx|
    vaddpd      %ymm2, %ymm5, %ymm5
    vmulpd      %ymm11, %ymm5, %ymm5            # * inv
    vmaxpd      %ymm5, %ymm3, %ymm3             # running max

    addq        $224, %rdx                      # 4 cells * 7 doubles * 8 B
    subq        $4, %rcx
    cmpq        $4, %rcx
    jge         .Lvec_loop

    // horizontal max of ymm3 -> xmm7
    vextractf128 $1, %ymm3, %xmm0
    vmaxpd      %xmm0, %xmm3, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vmaxsd      %xmm1, %xmm0, %xmm7

.Ltail:
    testq       %rcx, %rcx
    jle         .Ldone_loop

.Ltail_loop:
    vmovsd      0(%rdx), %xmm0                  # dens
    vmovsd      8(%rdx), %xmm1                  # velx
    vmovsd      32(%rdx), %xmm2                 # pres
    vmovsd      40(%rdx), %xmm4                 # gamc
    vmulsd      %xmm2, %xmm4, %xmm4
    vdivsd      %xmm0, %xmm4, %xmm4
    vsqrtsd     %xmm4, %xmm4, %xmm4
    vandpd      %xmm10, %xmm1, %xmm1            # |velx|
    vaddsd      %xmm4, %xmm1, %xmm1
    vmulsd      %xmm8, %xmm1, %xmm1
    vmaxsd      %xmm1, %xmm7, %xmm7

    addq        $56, %rdx
    decq        %rcx
    jnz         .Ltail_loop

.Ldone_loop:
    vxorpd      %xmm0, %xmm0, %xmm0
    vucomisd    %xmm0, %xmm7
    jp          .Lnonzero                       # NaN -> treat as != 0
    jne         .Lnonzero
    vmovsd      .LC_dblmax(%rip), %xmm0
    vzeroupper
    ret

.Lnonzero:
    vdivsd      %xmm7, %xmm9, %xmm0             # cfl / maxrate
    vzeroupper
    ret
    .cfi_endproc
    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 8
.LC_absmask:
    .quad 0x7fffffffffffffff
.LC_one:
    .double 1.0
.LC_dblmax:
    .quad 0x7fefffffffffffff
