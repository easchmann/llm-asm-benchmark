.section .text
.globl sort8
.type sort8, @function

.macro SORT4 reg
    /* Step 1: distance 1 (0,1) (2,3) */
    vpermpd $0x4E, \reg, %ymm2
    vpcmpgtq \reg, %ymm2, %ymm3
    vblendvpd %ymm3, \reg, %ymm2, %ymm4      /* min */
    vblendvpd %ymm3, %ymm2, \reg, %ymm5      /* max */
    vblendpd $0x5, %ymm5, %ymm4, \reg        /* combine: min,max,min,max */

    /* Step 2: distance 2 (0,2) (1,3) */
    vpermpd $0xB1, \reg, %ymm2
    vpcmpgtq \reg, %ymm2, %ymm3
    vblendvpd %ymm3, \reg, %ymm2, %ymm4      /* min */
    vblendvpd %ymm3, %ymm2, \reg, %ymm5      /* max */
    vblendpd $0x3, %ymm5, %ymm4, \reg        /* combine: min,min,max,max */

    /* Step 3: distance 1 (1,2) */
    vpermpd $0xD8, \reg, %ymm2
    vpcmpgtq \reg, %ymm2, %ymm3
    vblendvpd %ymm3, \reg, %ymm2, %ymm4      /* min */
    vblendvpd %ymm3, %ymm2, \reg, %ymm5      /* max */
    vblendpd $0x3, %ymm5, %ymm4, \reg        /* combine: min,min,max,max */
.endm

.macro MERGE8 reg0, reg1
    /* Reverse second half to make bitonic sequence (asc, desc) */
    vpermpd $0x1B, \reg1, \reg1

    /* Stage 1: distance 4 */
    vpcmpgtq \reg0, \reg1, %ymm2             /* mask = (reg0 > reg1) */
    vblendvpd %ymm2, \reg0, \reg1, %ymm3     /* min -> ymm3 */
    vblendvpd %ymm2, \reg1, \reg0, %ymm4     /* max -> ymm4 */
    vmovdqa %ymm3, \reg0                     /* first half bitonic */
    vmovdqa %ymm4, \reg1                     /* second half bitonic */

    /* Stage 2: distance 2 on both halves */
    vpermpd $0xB1, \reg0, %ymm3
    vpermpd $0xB1, \reg1, %ymm4
    vpcmpgtq \reg0, %ymm3, %ymm5
    vpcmpgtq \reg1, %ymm4, %ymm6
    vblendvpd %ymm5, \reg0, %ymm3, %ymm7     /* min0 */
    vblendvpd %ymm6, \reg1, %ymm4, %ymm8     /* min1 */
    vblendvpd %ymm5, %ymm3, \reg0, %ymm3     /* max0 */
    vblendvpd %ymm6, %ymm4, \reg1, %ymm4     /* max1 */
    vblendpd $0x3, %ymm3, %ymm7, \reg0       /* combine min0,max0 */
    vblendpd $0x3, %ymm4, %ymm8, \reg1       /* combine min1,max1 */

    /* Stage 3: distance 1 on both halves */
    vpermpd $0x4E, \reg0, %ymm3
    vpermpd $0x4E, \reg1, %ymm4
    vpcmpgtq \reg0, %ymm3, %ymm5
    vpcmpgtq \reg1, %ymm4, %ymm6
    vblendvpd %ymm5, \reg0, %ymm3, %ymm7     /* min0 */
    vblendvpd %ymm6, \reg1, %ymm4, %ymm8     /* min1 */
    vblendvpd %ymm5, %ymm3, \reg0, %ymm3     /* max0 */
    vblendvpd %ymm6, %ymm4, \reg1, %ymm4     /* max1 */
    vblendpd $0x5, %ymm3, %ymm7, \reg0       /* combine min0,max0 */
    vblendpd $0x5, %ymm4, %ymm8, \reg1       /* combine min1,max1 */
.endm

sort8:
    /* Save callee-saved YMM registers (ymm6-ymm15) */
    sub $320, %rsp
    vmovdqu %ymm6, 0(%rsp)
    vmovdqu %ymm7, 32(%rsp)
    vmovdqu %ymm8, 64(%rsp)
    vmovdqu %ymm9, 96(%rsp)
    vmovdqu %ymm10, 128(%rsp)
    vmovdqu %ymm11, 160(%rsp)
    vmovdqu %ymm12, 192(%rsp)
    vmovdqu %ymm13, 224(%rsp)
    vmovdqu %ymm14, 256(%rsp)
    vmovdqu %ymm15, 288(%rsp)

    /* Loop counter = n / 8 */
    mov %rdi, %rcx
    shr $3, %rcx
    test %rcx, %rcx
    jz .Ldone

.Lloop:
    /* Load 8 elements (two YMM registers) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* Sort each half of 4 elements ascending */
    SORT4 %ymm0
    SORT4 %ymm1

    /* Merge two sorted halves into one sorted 8-element sequence */
    MERGE8 %ymm0, %ymm1

    /* Store results */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add $64, %rsi
    dec %rcx
    jnz .Lloop

.Ldone:
    /* Restore callee-saved YMM registers */
    vmovdqu 0(%rsp), %ymm6
    vmovdqu 32(%rsp), %ymm7
    vmovdqu 64(%rsp), %ymm8
    vmovdqu 96(%rsp), %ymm9
    vmovdqu 128(%rsp), %ymm10
    vmovdqu 160(%rsp), %ymm11
    vmovdqu 192(%rsp), %ymm12
    vmovdqu 224(%rsp), %ymm13
    vmovdqu 256(%rsp), %ymm14
    vmovdqu 288(%rsp), %ymm15
    add $320, %rsp
    ret

.size sort8, .-sort8
