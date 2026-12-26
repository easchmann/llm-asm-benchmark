/* ni_flattening.S - x86-64 AVX2 implementation */
.section .rodata
.align 32
/* Integer index offsets (bytes) */
stride:         .quad 0, 56, 112, 168
inc:            .quad 224, 224, 224, 224
c_p_im2:        .quad -80, -80, -80, -80
c_p_im1:        .quad -24, -24, -24, -24
c_p_ip1:        .quad 88, 88, 88, 88
c_p_ip2:        .quad 144, 144, 144, 144
c_gamma:        .quad 40, 40, 40, 40
c_p_i:          .quad 32, 32, 32, 32
c_velx_i:       .quad 8, 8, 8, 8
c_velx_ip1:     .quad 64, 64, 64, 64

/* Double constants */
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
c_1e_99:        .quad 0x42B658E4F0A3C8F5, 0x42B658E4F0A3C8F5, 0x42B658E4F0A3C8F5, 0x42B658E4F0A3C8F5
c_0p85:         .quad 0x3FECCCCCCCCCCCCD, 0x3FECCCCCCCCCCCCD, 0x3FECCCCCCCCCCCCD, 0x3FECCCCCCCCCCCCD
c_10:           .quad 0x4024000000000000, 0x4024000000000000, 0x4024000000000000, 0x4024000000000000
c_0p75:         .quad 0x3FE8000000000000, 0x3FE8000000000000, 0x3FE8000000000000, 0x3FE8000000000000
c_2:            .quad 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
c_1:            .quad 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000
c_0:            .quad 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000

.section .text
.global ni_flattening
.type ni_flattening, @function
ni_flattening:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r15

    /* Arguments: rdi = n, rsi = q, rdx = flat */
    mov     %rdx, %r8                 /* r8 = flat pointer */

    /* Compute n_vec = n/4, n_rem = n%4 */
    mov     %rdi, %rax
    xor     %rdx, %rdx
    mov     $4, %rcx
    div     %rcx
    mov     %rax, %r9                 /* r9 = n_vec */
    mov     %rdx, %r10                /* r10 = n_rem */

    /* Prepare base pointer for vector loop: ymm0 = addresses of density for cells 0,1,2,3 */
    /* q_base = q + 14 (doubles) = q + 112 (bytes) */
    lea     112(%rsi), %rax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0         /* ymm0 = base address of cell 0 density */
    vmovdqa stride(%rip), %ymm1       /* ymm1 = [0, 56, 112, 168] */
    vpaddq  %ymm1, %ymm0, %ymm0       /* ymm0 = base addresses for i=0,1,2,3 */

    /* Load constant vectors */
    vmovdqa inc(%rip), %ymm2          /* ymm2 = [224, 224, 224, 224] */
    vmovdqa abs_mask(%rip), %ymm15    /* ymm15 = abs mask */
    vmovdqa c_1e_99(%rip), %ymm14     /* ymm14 = 1e-99 */
    vmovdqa c_0p85(%rip), %ymm13      /* ymm13 = 0.85 */
    vmovdqa c_10(%rip), %ymm12        /* ymm12 = 10.0 */
    vmovdqa c_1(%rip), %ymm11         /* ymm11 = 1.0 */
    vmovdqa c_0(%rip), %ymm10         /* ymm10 = 0.0 */

    xor     %r15, %r15                /* r15 = 0 (base for gather) */

    /* Vector loop */
    mov     %r9, %rcx                 /* loop counter */
    test    %rcx, %rcx
    jz      2f                        /* skip if n_vec == 0 */

1:  /* Gather p_im2 -> ymm3 */
    vpcmpeqd %ymm3, %ymm3, %ymm3      /* set mask all 1s */
    vmovdqa c_p_im2(%rip), %ymm4
    vpaddq  %ymm0, %ymm4, %ymm4
    vgatherdpd %ymm3, (%r15, %ymm4, 1), %ymm3

    /* Gather p_im1 -> ymm4 */
    vpcmpeqd %ymm4, %ymm4, %ymm4
    vmovdqa c_p_im1(%rip), %ymm5
    vpaddq  %ymm0, %ymm5, %ymm5
    vgatherdpd %ymm4, (%r15, %ymm5, 1), %ymm4

    /* Gather p_ip1 -> ymm5 */
    vpcmpeqd %ymm5, %ymm5, %ymm5
    vmovdqa c_p_ip1(%rip), %ymm6
    vpaddq  %ymm0, %ymm6, %ymm6
    vgatherdpd %ymm5, (%r15, %ymm6, 1), %ymm5

    /* Gather p_ip2 -> ymm6 */
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vmovdqa c_p_ip2(%rip), %ymm7
    vpaddq  %ymm0, %ymm7, %ymm7
    vgatherdpd %ymm6, (%r15, %ymm7, 1), %ymm6

    /* Gather gamma -> ymm7 */
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vmovdqa c_gamma(%rip), %ymm8
    vpaddq  %ymm0, %ymm8, %ymm8
    vgatherdpd %ymm7, (%r15, %ymm8, 1), %ymm7

    /* Gather p_i -> ymm8 */
    vpcmpeqd %ymm8, %ymm8, %ymm8
    vmovdqa c_p_i(%rip), %ymm9
    vpaddq  %ymm0, %ymm9, %ymm9
    vgatherdpd %ymm8, (%r15, %ymm9, 1), %ymm8

    /* Gather velx_i -> ymm9 */
    vpcmpeqd %ymm9, %ymm9, %ymm9
    vmovdqa c_velx_i(%rip), %ymm10
    vpaddq  %ymm0, %ymm10, %ymm10
    vgatherdpd %ymm9, (%r15, %ymm10, 1), %ymm9

    /* Gather velx_ip1 -> ymm10 */
    vpcmpeqd %ymm10, %ymm10, %ymm10
    vmovdqa c_velx_ip1(%rip), %ymm11
    vpaddq  %ymm0, %ymm11, %ymm11
    vgatherdpd %ymm10, (%r15, %ymm11, 1), %ymm10

    /* Constants reloaded for arithmetic (ymm11-ymm15 were overwritten) */
    vmovdqa c_0p85(%rip), %ymm13      /* 0.85 */
    vmovdqa c_10(%rip), %ymm12        /* 10.0 */
    vmovdqa c_1(%rip), %ymm11         /* 1.0 */
    vmovdqa c_0(%rip), %ymm10         /* 0.0 */

    /* Arithmetic */
    /* dp = p_ip1 - p_im1 (ymm11) */
    vsubpd  %ymm4, %ymm5, %ymm11
    /* dp2 = p_ip2 - p_im2 (ymm12) */
    vsubpd  %ymm3, %ymm6, %ymm12

    /* fabs */
    vandpd  %ymm15, %ymm11, %ymm11
    vandpd  %ymm15, %ymm12, %ymm12

    /* dp2 = max(dp2, 1e-99) */
    vmaxpd  %ymm14, %ymm12, %ymm12

    /* Save dp for z calculation (ymm13) */
    vmovdqa %ymm11, %ymm13

    /* b = dp / dp2 (ymm11) */
    vdivpd  %ymm12, %ymm11, %ymm11

    /* gamma * p_i (ymm12) */
    vmulpd  %ymm8, %ymm7, %ymm12

    /* z = dp / (gamma * p_i) (ymm12) */
    vdivpd  %ymm12, %ymm13, %ymm12

    /* a = (0.85 - b) * 10 (ymm13) */
    vsubpd  %ymm11, %ymm13, %ymm13    /* 0.85 - b */
    vmulpd  %ymm12, %ymm13, %ymm13    /* * 10 */

    /* clamp a to [0, 1] */
    vmaxpd  %ymm10, %ymm13, %ymm13
    vminpd  %ymm11, %ymm13, %ymm13

    /* f = a initially (in ymm13). Compute fz if velx_ip1 < velx_i */
    /* Compare velx_i (ymm9) > velx_ip1 (ymm10) -> mask in ymm14 */
    vcmpgtpd %ymm10, %ymm9, %ymm14

    /* fz = (0.75 - z) * 2 (ymm15) */
    vmovdqa c_0p75(%rip), %ymm15
    vsubpd  %ymm12, %ymm15, %ymm15    /* 0.75 - z */
    vmovdqa c_2(%rip), %ymm12
    vmulpd  %ymm12, %ymm15, %ymm15    /* * 2 */
    vminpd  %ymm11, %ymm15, %ymm15    /* min(fz, 1) */

    /* f = max(a, fz) where velx_i > velx_ip1 */
    vblendvpd %ymm14, %ymm15, %ymm13, %ymm13  /* ymm13 = mask ? fz : a */

    /* f = min(f, 1) */
    vminpd  %ymm11, %ymm13, %ymm13

    /* Store result */
    vmovupd %ymm13, (%r8)

    /* Advance pointers */
    vpaddq  %ymm2, %ymm0, %ymm0       /* next 4 cells */
    add     $32, %r8                  /* flat += 4 * 8 */

    dec     %rcx
    jnz     1b

2:  /* Scalar remainder loop */
    test    %r10, %r10
    jz      3f

    /* Extract first density address from ymm0 (cell 4*n_vec) */
    vmovq   %xmm0, %r12               /* r12 = density pointer for current cell */

    /* Load scalar constants into xmm regs */
    movsd   abs_mask(%rip), %xmm15
    movsd   c_1e_99(%rip), %xmm14
    movsd   c_0p85(%rip), %xmm13
    movsd   c_10(%rip), %xmm12
    movsd   c_0p75(%rip), %xmm11
    movsd   c_2(%rip), %xmm10
    movsd   c_1(%rip), %xmm9
    movsd   c_0(%rip), %xmm8

3:  /* Scalar loop body */
    /* Offsets from density pointer (r12): */
    /* p_im2: -80, p_im1: -24, p_i: 32, p_ip1: 88, p_ip2: 144 */
    /* gamma: 40, velx_i: 8, velx_ip1: 64 */

    movsd   -80(%r12), %xmm0          /* p_im2 */
    movsd   -24(%r12), %xmm1          /* p_im1 */
    movsd   88(%r12), %xmm2           /* p_ip1 */
    movsd   144(%r12), %xmm3          /* p_ip2 */
    movsd   40(%r12), %xmm4           /* gamma */
    movsd   32(%r12), %xmm5           /* p_i */
    movsd   8(%r12), %xmm6            /* velx_i */
    movsd   64(%r12), %xmm7           /* velx_ip1 */

    subsd   %xmm1, %xmm2              /* dp = p_ip1 - p_im1 */
    subsd   %xmm0, %xmm3              /* dp2 = p_ip2 - p_im2 */

    andpd   %xmm15, %xmm2             /* fabs(dp) */
    andpd   %xmm15, %xmm3             /* fabs(dp2) */

    maxsd   %xmm14, %xmm3             /* dp2 = max(dp2, 1e-99) */

    movsd   %xmm2, %xmm0              /* save dp */
    divsd   %xmm3, %xmm2              /* b = dp / dp2 */

    mulsd   %xmm5, %xmm4              /* gamma * p_i */
    divsd   %xmm4, %xmm0              /* z = dp / (gamma * p_i) */

    movsd   %xmm13, %xmm3             /* 0.85 */
    subsd   %xmm2, %xmm3              /* 0.85 - b */
    mulsd   %xmm12, %xmm3             /* a = (0.85 - b) * 10 */

    maxsd   %xmm8, %xmm3              /* max(a, 0) */
    minsd   %xmm9, %xmm3              /* min(a, 1) -> a in xmm3 */

    ucomisd %xmm7, %xmm6              /* compare velx_ip1, velx_i (velx_i > velx_ip1?) */
    jae     4f                        /* if velx_ip1 >= velx_i, skip fz */

    movsd   %xmm11, %xmm2             /* 0.75 */
    subsd   %xmm0, %xmm2              /* 0.75 - z */
    mulsd   %xmm10, %xmm2             /* fz = (0.75 - z) * 2 */
    minsd   %xmm9, %xmm2              /* min(fz, 1) */
    maxsd   %xmm2, %xmm3              /* f = max(a, fz) */

4:  movsd   %xmm3, (%r8)              /* store flat[i] */

    add     $56, %r12                 /* next cell (7 doubles * 8) */
    add     $8, %r8
    dec     %r10
    jnz     3b

3:  vzeroupper
    pop     %r15
    pop     %r12
    pop     %rbp
    ret

.size ni_flattening, .-ni_flattening
