.section .text
.globl sort8
.type sort8, @function

.macro SORT4 data
    vmovdqa \data, %ymm10
    vpermpd $0xB1, %ymm10, %ymm9
    vpcmpgtq %ymm10, %ymm9, %ymm11
    vblendvpd %ymm11, %ymm10, %ymm9, \data
    vblendvpd %ymm11, %ymm9, %ymm10, %ymm9
    vblendvpd %ymm6, %ymm9, \data, \data

    vmovdqa \data, %ymm10
    vpermpd $0x4E, %ymm10, %ymm9
    vpcmpgtq %ymm10, %ymm9, %ymm11
    vblendvpd %ymm11, %ymm10, %ymm9, \data
    vblendvpd %ymm11, %ymm9, %ymm10, %ymm9
    vblendvpd %ymm7, %ymm9, \data, \data

    vmovdqa \data, %ymm10
    vpermpd $0xD8, %ymm10, %ymm9
    vpcmpgtq %ymm10, %ymm9, %ymm11
    vblendvpd %ymm11, %ymm10, %ymm9, \data
    vblendvpd %ymm11, %ymm9, %ymm10, %ymm9
    vblendvpd %ymm8, %ymm9, \data, \data
.endm

sort8:
    /* Save callee-saved YMM registers */
    sub $224, %rsp
    vmovdqu %ymm6, 0(%rsp)
    vmovdqu %ymm7, 32(%rsp)
    vmovdqu %ymm8, 64(%rsp)
    vmovdqu %ymm9, 96(%rsp)
    vmovdqu %ymm10, 128(%rsp)
    vmovdqu %ymm11, 160(%rsp)
    vmovdqu %ymm12, 192(%rsp)

    /* Load blend masks */
    vmovdqa mask_odd(%rip), %ymm6
    vmovdqa mask_2_3(%rip), %ymm7
    vmovdqa mask_mid(%rip), %ymm8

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

    /* Reverse second half to make bitonic sequence */
    vpermpd $0x1B, %ymm1, %ymm1

    /* Stage 1: distance 4 */
    vpermpd $0x1B, %ymm1, %ymm9          // ymm9 = second half ascending
    vpcmpgtq %ymm0, %ymm9, %ymm12        // mask = (ymm9 > ymm0)
    vblendvpd %ymm12, %ymm0, %ymm9, %ymm10  // mins = min(ymm9, ymm0)
    vblendvpd %ymm12, %ymm9, %ymm0, %ymm11  // maxs = max(ymm9, ymm0)
    vmovdqa %ymm10, %ymm0                // first half = mins
    vpermpd $0x1B, %ymm11, %ymm1         // second half = reverse(maxs)

    /* Stage 2: distance 2 */
    vpermpd $0x1B, %ymm1, %ymm9          // ymm9 = second half ascending

    /* First half */
    vmovdqa %ymm0, %ymm10
    vpermpd $0x4E, %ymm10, %ymm11
    vpcmpgtq %ymm10, %ymm11, %ymm12
    vblendvpd %ymm12, %ymm10, %ymm11, %ymm0
    vblendvpd %ymm12, %ymm11, %ymm10, %ymm11
    vblendvpd %ymm7, %ymm11, %ymm0, %ymm0

    /* Second half */
    vmovdqa %ymm9, %ymm10
    vpermpd $0x4E, %ymm10, %ymm11
    vpcmpgtq %ymm10, %ymm11, %ymm12
    vblendvpd %ymm12, %ymm10, %ymm11, %ymm9
    vblendvpd %ymm12, %ymm11, %ymm10, %ymm11
    vblendvpd %ymm7, %ymm11, %ymm9, %ymm9

    vpermpd $0x1B, %ymm9, %ymm1          // second half back to descending

    /* Stage 3: distance 1 */
    /* First half */
    vmovdqa %ymm0, %ymm9
    vpermpd $0xB1, %ymm9, %ymm10
    vpcmpgtq %ymm9, %ymm10, %ymm12
    vblendvpd %ymm12, %ymm9, %ymm10, %ymm0
    vblendvpd %ymm12, %ymm10, %ymm9, %ymm10
    vblendvpd %ymm6, %ymm10, %ymm0, %ymm0

    /* Second half */
    vpermpd $0x1B, %ymm1, %ymm9          // ymm9 = second half ascending
    vmovdqa %ymm9, %ymm10
    vpermpd $0xB1, %ymm10, %ymm11
    vpcmpgtq %ymm10, %ymm11, %ymm12
    vblendvpd %ymm12, %ymm10, %ymm11, %ymm9
    vblendvpd %ymm12, %ymm11, %ymm10, %ymm11
    vblendvpd %ymm6, %ymm11, %ymm9, %ymm9
    vpermpd $0x1B, %ymm9, %ymm1          // second half back to descending

    /* Store results */
    vpermpd $0x1B, %ymm1, %ymm9          // ymm9 = last 4 ascending
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm9, 32(%rsi)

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
    add $224, %rsp
    ret

.section .rodata
.align 32
mask_odd:
    .quad 0, -1, 0, -1
mask_2_3:
    .quad 0, 0, -1, -1
mask_mid:
    .quad 0, 0, -1, 0
